#!/usr/bin/env python3
"""NRMSE statistics over independent random runs.

The course asks for "the worst case NRMSE and the average NRMSE (across all the
random samples)".  That admits two readings, so this script reports both rather
than betting on one:

  * per run     : NRMSE_r = RMSE_r / (max y_r - min y_r), the standard NRMSE of
                  that run, plus the peak single-sample error in output LSB
  * across runs : mean and maximum of NRMSE_r

The old "worst case" number (peak |e| / span inside one run) is kept, but
labelled as what it actually is -- a peak error, not an RMS-normalised figure --
so that it cannot be confused with an NRMSE.

Usage:  python3 scripts/nrmse_stats.py [runs] [samples-per-run]
"""
import os
import re
import statistics
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)

RTL = ["rtl/fir_alu.v", "rtl/fir_cmem.v", "rtl/fir_win.v",
       "rtl/fir_sync.v", "rtl/fir_core.v", "tb/fir_golden.v",
       "tb/tb_fir_core.v"]

SEEDS = [1, 12345, 424242, 976431, 5556667, 2027, 314159, 271828,
         8675309, 480000]


def run(seed, ntest):
    subprocess.run(["iverilog", "-g2012", "-o", "sim/nr.vvp",
                    "-s", "tb_fir_core"] + RTL,
                   check=True, capture_output=True)
    out = subprocess.run(["./sim/nr.vvp", "+SEED=%d" % seed,
                          "+NTEST=%d" % ntest],
                         check=True, capture_output=True, text=True).stdout

    def grab(key):
        m = re.search(key + r"\s*:?\s+([-0-9.]+)", out)
        return float(m.group(1)) if m else float("nan")

    m = re.search(r"golden y range\s+([-0-9.]+) \.\. ([-0-9.]+) \(span ([0-9.]+)\)",
                  out)
    span = float(m.group(3)) if m else float("nan")
    return dict(seed=seed,
                nrmse=grab("NRMSE  average"),      # == RMSE / span
                peak_lsb=grab("max abs error") * 512.0,
                span=span,
                passed="RESULT: PASS" in out)


def main():
    nruns = int(sys.argv[1]) if len(sys.argv) > 1 else 10
    ntest = int(sys.argv[2]) if len(sys.argv) > 2 else 10000

    rows = []
    for s in SEEDS[:nruns]:
        r = run(s, ntest)
        rows.append(r)
        print("  seed %-8d  NRMSE %7.4f %%   peak %6.3f LSB   span %6.3f   %s"
              % (r["seed"], r["nrmse"], r["peak_lsb"], r["span"],
                 "PASS" if r["passed"] else "FAIL"))

    vals = [r["nrmse"] for r in rows]
    peaks = [r["peak_lsb"] for r in rows]
    mean = statistics.fmean(vals)
    mx = max(vals)
    sd = statistics.stdev(vals) if len(vals) > 1 else 0.0

    print()
    print("runs                 : %d x %d samples" % (len(rows), ntest))
    print("NRMSE per run        : %.4f .. %.4f %%" % (min(vals), max(vals)))
    print("average NRMSE        : %.4f %%  (mean of the per-run NRMSE)" % mean)
    print("worst-case NRMSE     : %.4f %%  (max of the per-run NRMSE)" % mx)
    print("std deviation        : %.4f %%" % sd)
    print("peak error, all runs : %.3f LSB of Q7.9" % max(peaks))
    print("failures             : %d" % sum(0 if r["passed"] else 1 for r in rows))

    lines = []
    lines.append("Table -- NRMSE over %d independent random runs, %d samples each"
                 % (len(rows), ntest))
    lines.append("")
    lines.append("  seed        NRMSE [%]   peak err [LSB]   golden span")
    lines.append("  " + "-" * 52)
    for r in rows:
        lines.append("  %-10d  %8.4f  %13.3f  %12.3f"
                     % (r["seed"], r["nrmse"], r["peak_lsb"], r["span"]))
    lines.append("  " + "-" * 52)
    lines.append("  mean        %8.4f  %13s  %12s"
                 % (mean, "", ""))
    lines.append("  max         %8.4f  %13.3f  %12s"
                 % (mx, max(peaks), ""))
    text = "\n".join(lines)

    os.makedirs("doc/results", exist_ok=True)
    with open("doc/results/nrmse_runs.txt", "w", encoding="utf-8") as fh:
        fh.write(text + "\n")
    print()
    print(text)


if __name__ == "__main__":
    main()
