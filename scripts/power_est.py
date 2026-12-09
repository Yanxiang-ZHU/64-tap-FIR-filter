#!/usr/bin/env python3
"""Switched-capacitance dynamic power estimate from the gate netlist and a VCD.

PrimeTime PX is the signoff tool, and it is not available on this machine.  This
script computes the same first-order quantity from data that is available:

    P_dyn = V_dd^2 * sum_over_nets( C_load(net) * N01(net) ) / T_window

C_load is the sum of the sink pin capacitances taken from the liberty the netlist
was mapped against, and N01 is the number of 0->1 transitions in the VCD over a
window of T seconds.  Each 0->1 transition moves C_load * V_dd^2 of energy from
the supply, so this is the standard switched-capacitance model.

What it does not include, and what PTPX would add:
  * cell internal power (short-circuit and charge on internal nodes)
  * wire capacitance (no placement, so no extracted parasitics)
  * leakage
Report the number as an estimate for comparing design variants, not as signoff.

Run:
  python3 scripts/power_est.py --vcd sim/alu_LAT2.vcd --net syn/out/gate_pipe2.v
                               --lib syn/lib/Nangate45_typ.lib --vdd 1.1
"""
import argparse
import re
import sys
from collections import defaultdict


# --------------------------------------------------------------------- liberty
def liberty_pin_caps(path):
    """cell -> {pin: capacitance}, input pins only."""
    text = open(path, encoding="utf-8", errors="replace").read()
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)

    out = {}
    for cm in re.finditer(r"\bcell\s*\(\s*([\w]+)\s*\)\s*\{", text):
        name, body = cm.group(1), _match_brace(text, cm.end() - 1)
        pins = {}
        for pm in re.finditer(r"\bpin\s*\(\s*([\w\[\]]+)\s*\)\s*\{", body):
            pname, pbody = pm.group(1), _match_brace(body, pm.end() - 1)
            if "direction" not in pbody:
                continue
            if not re.search(r"direction\s*:\s*input", pbody):
                continue
            m = re.search(r"\bcapacitance\s*:\s*([0-9.eE+-]+)\s*;", pbody)
            if m:
                pins[pname] = float(m.group(1))
        if pins:
            out[name] = pins
    return out


def _match_brace(text, open_idx):
    """Return the text inside the {...} that starts at open_idx."""
    depth, i = 0, open_idx
    while i < len(text):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[open_idx + 1:i]
        i += 1
    raise ValueError("unbalanced braces")


# ---------------------------------------------------------------- gate netlist
def netlist_loads(path, caps):
    """net -> total sink pin capacitance."""
    txt = open(path, encoding="utf-8", errors="replace").read()
    load = defaultdict(float)
    missing = set()

    for m in re.finditer(r"\b([A-Z][\w]*)\s+(\\?\S+)\s*\(([^;]*?)\)\s*;", txt):
        cell, _inst, conns = m.group(1), m.group(2), m.group(3)
        pins = caps.get(cell)
        if pins is None:
            missing.add(cell)
            continue
        named = re.findall(r"\s*\.(\w+)\s*\(\s*([^)]*?)\s*\)", conns)
        if named:
            for pin, net in named:
                if pin in pins:
                    load[_strip(net)] += pins[pin]
        else:
            # positional: assume the liberty pin order is the port order
            items = [x.strip() for x in conns.split(",")]
            for pin, net in zip(list(pins), items):
                load[_strip(net)] += pins[pin]

    return load, missing


def _strip(net):
    net = net.strip()
    if net.startswith("\\"):
        net = net[1:]
    return net.strip()


# ------------------------------------------------------------------------- VCD
def vcd_toggles(path, want):
    """Return (net -> 0->1 transitions, net -> bus width, window in ticks).

    iverilog writes one `$var` per vector with its full width and emits changes
    as `b<value> <id>`.  A 0->1 transition count per bus is the popcount of
    (~last & new), which is exactly the number of bits that charged their load
    from the supply that edge.
    """
    meta = {}          # id -> (net name, width)
    last = {}          # id -> int value
    n01 = defaultdict(int)
    new1 = {}          # id -> (net, width) seen
    window = 0
    t0 = None

    with open(path, encoding="utf-8", errors="replace") as fh:
        in_header = True
        for line in fh:
            if in_header:
                if line.startswith("$var"):
                    parts = line.split()
                    if len(parts) >= 5 and parts[1] in ("wire", "reg"):
                        width = int(parts[2])
                        ident = parts[3]
                        name = parts[4]
                        if name in want:
                            meta[ident] = (name, width)
                elif line.startswith("$enddefinitions"):
                    in_header = False
                continue

            c = line[0]
            if c == "#":
                t = int(line[1:].strip())
                if t0 is None:
                    t0 = t
                window = t - t0
            elif c in "01xzXZ":
                ident = line[1:].strip()
                m = meta.get(ident)
                if m is None:
                    continue
                v = 1 if c == "1" else 0
                prev = last.get(ident, 0)
                if v and not prev:
                    n01[ident] += 1
                last[ident] = v
                new1[ident] = m
            elif c in "bB":
                bits, _, ident = line[1:].partition(" ")
                ident = ident.strip()
                m = meta.get(ident)
                if m is None:
                    continue
                v = _bits(bits)
                prev = last.get(ident, 0)
                risen = (~prev) & v
                if risen:
                    n01[ident] += bin(risen).count("1")
                last[ident] = v
                new1[ident] = m

    per_net = defaultdict(int)
    width = {}
    for ident, cnt in n01.items():
        net, w = new1[ident]
        per_net[net] += cnt
        width[net] = w
    for ident, (net, w) in new1.items():
        width.setdefault(net, w)
    return per_net, width, window


def _bits(s):
    s = s.strip()
    if s in ("x", "z", "X", "Z"):
        return 0
    try:
        return int(s, 2)
    except ValueError:
        return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--vcd", required=True)
    ap.add_argument("--net", required=True)
    ap.add_argument("--lib", required=True)
    ap.add_argument("--vdd", type=float, default=1.1)
    ap.add_argument("--vcdunit", default="1ps", help="VCD timescale")
    a = ap.parse_args()

    caps = liberty_pin_caps(a.lib)
    # Capacitance in this liberty is in fF: `capacitive_load_unit (1,ff)`.
    FF = 1e-15
    load, missing = netlist_loads(a.net, caps)
    if missing:
        print("WARNING: cells without a liberty entry:", sorted(missing)[:8])

    want = set(load)
    n01, width, window = vcd_toggles(a.vcd, want)

    unit = {"1fs": 1e-15, "1ps": 1e-12, "1ns": 1e-9}[a.vcdunit]
    T = window * unit
    if T <= 0:
        raise SystemExit("empty VCD window")

    # A liberty pin capacitance is the whole bus, so split it across the bits.
    sw_cap = 0.0        # sum C * N01, in farad-events
    hit = 0
    for net, c in load.items():
        n = n01.get(net, 0)
        if not n:
            continue
        hit += 1
        w = max(width.get(net, 1), 1)
        sw_cap += (c / w) * n

    sw_f = sw_cap * FF                  # farad-events
    p = a.vdd ** 2 * sw_f / T
    ncyc = T / (1.25e-9)
    print("nets in netlist        : %d" % len(load))
    print("nets seen in VCD       : %d" % hit)
    print("window                 : %.1f ns  (%.0f cycles at 1.25 ns)" % (T * 1e9, ncyc))
    print("sum C_load             : %.1f pF total" % (sum(load.values()) * FF * 1e12))
    print("switched C per cycle   : %.2f pF" % (sw_f / ncyc * 1e12))
    print("switched C * N01       : %.1f pF-events" % (sw_f * 1e12))
    print("V_dd                   : %.2f V" % a.vdd)
    print("P_dyn (estimate)       : %.2f mW" % (p * 1e3))
    print("energy per group       : %.1f pJ" % (p * T / ncyc / 1e-12))
    return 0


if __name__ == "__main__":
    sys.exit(main())
