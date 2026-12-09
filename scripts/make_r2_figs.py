#!/usr/bin/env python3
"""Report #2 figure: PPA against pipeline depth, single column, two panels.

(a) maximum clock frequency and area against the number of pipeline stages,
with the 800 MHz target drawn in.  (b) the measured critical path of each
variant against the same target: the path stops shrinking once the multiplier
stage is the whole path, which is why extra stages stop paying.

Style: IEEE single column, Times New Roman, white background, no grid, thin
black lines, open markers, vector PDF plus PNG.
"""
import json
import os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "doc", "results", "r2_ppa.json")
OUT = os.path.join(ROOT, "report2", "figures", "ppa")


def main():
    d = json.load(open(SRC, encoding="utf-8"))
    rows = sorted(d["ppa"], key=lambda r: r["stages"])
    st = [r["stages"] for r in rows]
    fm = [r["fmax_mhz"] for r in rows]
    ar = [r["area_um2"] / 1000.0 for r in rows]
    cp = [d["crit_path_ns"]["pipe%d" % s] for s in st]
    tgt_ns = d["target_period_ns"]
    tgt_mhz = 1000.0 / tgt_ns

    plt.rcParams.update({
        "font.family": "serif",
        "font.serif": ["Times New Roman", "DejaVu Serif"],
        "font.size": 8,
        "axes.linewidth": 0.6,
        "xtick.major.width": 0.6,
        "ytick.major.width": 0.6,
        "xtick.major.size": 2.6,
        "ytick.major.size": 2.6,
        "xtick.direction": "in",
        "ytick.direction": "in",
        "mathtext.fontset": "stix",
    })

    fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(3.4, 3.1), sharex=True,
                                   gridspec_kw={"hspace": 0.13})

    mk = dict(marker="o", ms=4.0, mfc="white", mec="black", mew=0.8, lw=0.8,
              color="black")

    ax1.plot(st, fm, **mk)
    ax1.axhline(tgt_mhz, color="0.45", lw=0.7, ls=(0, (4, 2)))
    ax1.text(2.02, tgt_mhz + 22, "800 MHz target", fontsize=6.3, color="0.30")
    ax1.set_ylabel("$f_{\\max}$ (MHz)", fontsize=7.5, labelpad=3)
    ax1.set_ylim(0, 900)
    ax1.set_yticks([0, 200, 400, 600, 800])
    ax1.text(-0.24, 1.02, "(a)", transform=ax1.transAxes, fontsize=8)

    ax1b = ax1.twinx()
    ax1b.plot(st, ar, marker="s", ms=4.0, mfc="0.75", mec="black", mew=0.8,
              lw=0.8, ls=(0, (1, 1.4)), color="0.25")
    ax1b.set_ylabel("area ($10^3\\,\\mu$m$^2$)", fontsize=7.5, labelpad=3)
    ax1b.set_ylim(15.5, 17.8)
    ax1b.set_yticks([16.0, 16.5, 17.0, 17.5])
    ax1b.tick_params(direction="in", width=0.6, length=2.6)
    ax1b.spines["top"].set_visible(False)
    ax1.spines["top"].set_visible(False)

    ax1.legend(handles=[
        Line2D([], [], marker="o", ms=4.0, mfc="white", mec="black", mew=0.8,
               lw=0.8, color="black", label="$f_{\\max}$, left"),
        Line2D([], [], marker="s", ms=4.0, mfc="0.75", mec="black", mew=0.8,
               lw=0.8, ls=(0, (1, 1.4)), color="0.25",
               label="area, right")],
        frameon=False, fontsize=6.0, loc="lower right", handlelength=1.5,
        borderpad=0.1, labelspacing=0.2)

    ax2.plot(st, cp, **mk)
    ax2.axhline(tgt_ns, color="0.45", lw=0.7, ls=(0, (4, 2)))
    ax2.text(2.02, tgt_ns + 0.05, "1.25 ns budget", fontsize=6.3, color="0.30")
    ax2.annotate("multiplier stage:\npath stops shrinking",
                 xy=(3.92, cp[-1]), xytext=(2.55, 1.40), fontsize=6.3,
                 color="0.25",
                 arrowprops=dict(arrowstyle="->", lw=0.6, color="0.35",
                                 shrinkA=2, shrinkB=3))
    ax2.set_ylabel("critical path (ns)", fontsize=7.5, labelpad=3)
    ax2.set_xlabel("pipeline stages")
    ax2.set_ylim(0, 2.2)
    ax2.set_yticks([0, 0.5, 1.0, 1.5, 2.0])
    ax2.set_xticks(st)
    ax2.set_xlim(1.7, 4.3)
    ax2.spines["top"].set_visible(False)
    ax2.spines["right"].set_visible(False)
    ax2.text(-0.24, 1.02, "(b)", transform=ax2.transAxes, fontsize=8)

    fig.subplots_adjust(left=0.185, right=0.815, top=0.955, bottom=0.115)
    fig.savefig(OUT + ".pdf")
    fig.savefig(OUT + ".png", dpi=300)
    print("wrote", OUT + ".pdf")


if __name__ == "__main__":
    main()
