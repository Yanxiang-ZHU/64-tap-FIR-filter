#!/usr/bin/env python3
"""Accuracy figure for Report #1: two stacked panels sharing the x axis.

(a) normalised RMS error in percent, (b) peak single-sample error in output LSB,
both against product word length.  The message is narrow on purpose: from 20 bit
upward the peak error sits on 1/2 LSB, which is exactly the Q7.9 output
rounding, so extra internal precision buys nothing.

Style: single-column IEEE figure, Times New Roman, white background, no grid,
thin black lines, open markers, vector PDF plus a PNG preview.
"""
import json
import os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "doc", "results", "r1_sweep.json")
OUT = os.path.join(ROOT, "report1", "figures", "accuracy")


def parse(path):
    """Read the product-width sweep written by the r1 sweep driver.

    Each entry is [NRMSE_avg %, NRMSE_max %, peak LSB, pass].  Panel (a) plots
    NRMSE_avg and panel (b) the peak error, so both panels agree with Table I.
    """
    data = json.load(open(path, encoding="utf-8"))["PW"]
    keys = sorted(data, key=int)
    pw = [int(k) for k in keys]
    nrmse = [data[k][0] for k in keys]
    peak = [data[k][2] for k in keys]
    return pw, nrmse, peak


def main():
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

    pw, nrmse, peak = parse(SRC)
    if not pw:
        raise SystemExit("no data rows parsed from " + SRC)

    fig, (ax1, ax2) = plt.subplots(
        2, 1, figsize=(3.4, 2.55), sharex=True,
        gridspec_kw={"height_ratios": [1, 1], "hspace": 0.12})

    x = list(range(len(pw)))
    mk = dict(marker="o", ms=4.0, mfc="white", mec="black", mew=0.8,
              ls="-", color="black", lw=0.8)

    ax1.plot(x, [v * 1e3 for v in nrmse], **mk)
    ax1.set_ylabel(r"NRMSE ($10^{-3}$ %)", fontsize=7.5, labelpad=3)
    ax1.set_ylim(2.50, 2.80)
    ax1.set_yticks([2.5, 2.6, 2.7, 2.8])

    ax2.plot(x, peak, **mk)
    ax2.axhline(0.5, color="0.45", lw=0.7, ls=(0, (4, 2)))
    ax2.text(0.06, 0.418, r"$\frac{1}{2}$ LSB $=$ Q7.9 output rounding",
             fontsize=6.5, color="0.30", va="bottom")
    ax2.set_ylabel("peak error (LSB)", fontsize=7.5, labelpad=3)
    ax2.set_ylim(0.40, 0.85)
    ax2.set_yticks([0.4, 0.5, 0.6, 0.7, 0.8])

    ax2.set_xticks(x)
    ax2.set_xticklabels([str(p) for p in pw])
    ax2.set_xlabel("product word length (bit)")
    ax1.set_xlim(-0.35, len(pw) - 0.65)

    for ax in (ax1, ax2):
        for s in ("top", "right"):
            ax.spines[s].set_visible(False)

    fig.subplots_adjust(left=0.185, right=0.975, top=0.955, bottom=0.155)
    fig.savefig(OUT + ".pdf")
    fig.savefig(OUT + ".png", dpi=300)
    print("wrote", OUT + ".pdf")
    print("PW   :", pw)
    print("NRMSE:", nrmse)
    print("peak :", peak)


if __name__ == "__main__":
    main()
