"""Draw the data figures of the report from saved result files (no simulation).

Usage:  python make_figures.py <path to oran_blackbox_arbiter>
"""
import csv
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.path.join(sys.argv[1], "results")
OUT = os.path.dirname(os.path.abspath(__file__))
plt.rcParams.update({"font.family": "serif", "font.serif": ["Times New Roman", "DejaVu Serif"],
                     "mathtext.fontset": "stix", "font.size": 9, "axes.linewidth": .6,
                     "axes.spines.top": False, "axes.spines.right": False,
                     "legend.frameon": False, "lines.linewidth": 1.2, "pdf.fonttype": 42})
NAMES = {"priority": "Priority", "average": "Average", "lp": "LP", "qp": "QP", "kkt": "KKT"}
LINE = {"lp": dict(color="k", ls="-", marker="o", ms=4),
        "qp": dict(color="k", ls="--", marker="s", ms=4, mfc="w"),
        "average": dict(color=".45", ls="-.", marker="^", ms=4, mfc="w"),
        "priority": dict(color=".45", ls=":", marker="x", ms=4),
        "kkt": dict(color="k", ls=":", marker="d", ms=4)}


def load(*path):
    with open(os.path.join(ROOT, *path), encoding="utf-8-sig") as f:
        return list(csv.DictReader(f))


def mean(v):
    return sum(v) / len(v)


def save(fig, name):
    fig.savefig(os.path.join(OUT, name + ".pdf"), bbox_inches="tight")
    plt.close(fig)


def weights():
    ticks = ["0.1", "0.3", "0.49", "0.5", "0.51", "0.7"]
    fig, axes = plt.subplots(1, 2, figsize=(6.3, 2.6), sharey=True)
    for ax, part, title in zip(axes, ("congestion", "light"), ("Congestion", "Light traffic")):
        for m in ("priority", "average", "lp", "qp"):
            y = [mean([float(r["peakDeviation"]) for r in load("A", "full", "weights", f"{part}_w{a}", "summary.csv")
                       if r["scenario"] == "spike" and r["method"] == m]) for a in ticks]
            ax.plot(range(6), y, label=NAMES[m], **LINE[m])
        ax.set_xticks(range(6), ticks)
        ax.set_title(title, fontsize=9)
        ax.set_xlabel("Weight of the faulty xApp (categories)")
        ax.grid(axis="y", lw=.3, color=".8")
    axes[0].set_ylabel(r"Peak deviation $D_{\mathrm{peak}}$")
    axes[0].legend(loc="upper left", fontsize=8)
    save(fig, "weights")


def fixture():
    rows = load("B", "fault_sweep.csv")
    fig, axes = plt.subplots(1, 2, figsize=(6.3, 2.5))
    agree = [r for r in rows if float(r["healthySpread"]) == 0]
    differ = [r for r in rows if float(r["healthySpread"]) > 0]
    x = [float(r["faultyWeight"]) for r in agree]
    for ax, data, key in ((axes[0], agree, "lpDeviation"), (axes[1], differ, "lpDistanceFromReference")):
        y = [float(r[key]) for r in data]
        n = sum(v <= .5 for v in x)
        for part in (slice(0, n), slice(n, None)):
            ax.plot(x[part], y[part], "k-o", ms=3, label="LP" if part.start == 0 else None)
        ax.axvline(.5, color=".6", lw=.6, ls=":")
        ax.set_ylim(-.01, .55)
        ax.set_xlabel(r"Faulty weight $\alpha$")
        ax.grid(axis="y", lw=.3, color=".8")
    axes[0].plot(x, [float(r["qpDeviation"]) for r in agree], "k--", label="QP")
    b = [(float(r["faultyWeight"]), float(r["lpBound"])) for r in differ if r["lpBound"] not in ("", "NaN")]
    axes[1].plot(*zip(*b), color=".45", ls="-.", label="Proved bound")
    axes[0].set_title("Healthy xApps agree", fontsize=9)
    axes[1].set_title(r"Healthy xApps differ by $\pm0.02$", fontsize=9)
    axes[0].set_ylabel(r"$\Vert x^{\rm fault}-x^{\rm clean}\Vert_1$")
    axes[1].set_ylabel(r"$\Vert x^{\rm fault}-x_0\Vert_1$")
    axes[0].legend(loc="upper left", fontsize=8)
    axes[1].legend(loc="center right", fontsize=8, bbox_to_anchor=(1.02, .45))
    fig.tight_layout()
    save(fig, "fixture")


def kpi():
    panels = [("servedMean_bps", 1e6, "Served (Mbit/s)"), ("bitsPerJ", 1e3, "Efficiency (kbit/J)"),
              ("jain", 1, "Jain index"), ("TV", 1e-3, r"TV ($\times10^{-3}$)")]
    methods = ("priority", "average", "lp", "qp")
    fig, axes = plt.subplots(2, 4, figsize=(6.5, 3.5))
    for row, M in zip(axes, (1, 3)):
        rows = [r for r in load("A", "full", "base", f"M{M}K3", "summary.csv") if r["scenario"] == "clean"]
        for ax, (key, scale, title) in zip(row, panels):
            for i, m in enumerate(methods):
                v = [float(r[key]) / scale for r in rows if r["method"] == m]
                ax.bar(i, mean(v), width=.7, color=("w", ".8", ".25", ".55")[i], edgecolor="k", lw=.6)
                ax.plot([i, i], [min(v), max(v)], "k-", lw=.8)
            ax.set_xticks(range(4), ["Pri.", "Avg.", "LP", "QP"], fontsize=7.5)
            ax.tick_params(axis="y", labelsize=7.5)
            if key == "jain":
                ax.set_ylim(.8, 1)
            if M == 1:
                ax.set_title(title, fontsize=8.5)
        row[0].set_ylabel(f"{M} cell{'s' if M > 1 else ''}")
    fig.tight_layout()
    save(fig, "kpi")


def runtime():
    rows = load("verification", "loop_timing_pooled.csv")
    fig, axes = plt.subplots(1, 2, figsize=(6.3, 2.6), sharey=True)
    for ax, M in zip(axes, (1, 3)):
        for m in ("lp", "qp", "kkt"):
            r = sorted((x for x in rows if x["method"] == m and int(x["M"]) == M), key=lambda x: int(x["K"]))
            K = [int(x["K"]) for x in r]
            med = [float(x["solverMedianMs"]) for x in r]
            p99 = [float(x["solverP99Ms"]) for x in r]
            ax.plot(K, med, label=NAMES[m], **LINE[m])
            ax.fill_between(K, med, p99, color=".85", lw=0)
        ax.axhline(100, color=".5", lw=.7, ls=":")
        ax.text(15, 108, "100 ms interval", ha="right", va="bottom", fontsize=7.5)
        ax.set_yscale("log")
        ax.set_ylim(.05, 300)
        ax.set_xticks((3, 5, 10, 15))
        ax.set_xlabel("Number of xApps $K$")
        ax.set_title(f"{M} cell{'s' if M > 1 else ''}", fontsize=9)
        ax.grid(axis="y", lw=.3, color=".8")
    axes[0].set_ylabel("Solver time (ms)")
    for y, name in ((4.2, "LP"), (.72, "QP"), (.062, "KKT")):
        axes[0].text(12.4, y, name, fontsize=8)
    save(fig, "runtime")


def extra():
    methods = [("lp", "LP", ".15"), ("lp_fill", "LP + fill", ".6"), ("qp", "QP", "w")]
    apps = ("throughput", "energy", "fairness")
    fig, axes = plt.subplots(2, 2, figsize=(6.3, 3.9), sharey=True)
    for row, part, traffic in zip(axes, ("M1_heavy", "M1_light"), ("Congestion", "Light")):
        rows = load("extra", f"faults_{part}.csv")
        for ax, asks in zip(row, ("everything", "nothing")):
            for i, (m, label, shade) in enumerate(methods):
                y = [mean([float(r["peakShift"]) for r in rows if r["method"] == m
                           and r["faultyXapp"] == str(k) and r["asks"] == asks]) for k in (1, 2, 3)]
                ax.bar([k + (i - 1) * .26 for k in range(3)], y, width=.24, color=shade,
                       edgecolor="k", lw=.6, label=label)
            ax.set_xticks(range(3), apps)
            ax.set_title(f"{traffic}, xApp asks for {asks}", fontsize=9)
            ax.grid(axis="y", lw=.3, color=".8")
            ax.set_axisbelow(True)
        row[0].set_ylabel("Peak deviation")
    axes[0][0].legend(loc="upper left", fontsize=8)
    fig.tight_layout()
    save(fig, "extra_faults")


def agreement():
    rows = load("verification", "c_postfix_cases.csv")
    x = range(1, len(rows) + 1)
    fig, ax = plt.subplots(figsize=(5.6, 2.4))
    ax.semilogy(x, [max(float(r["xDiffInf"]), 1e-17) for r in rows], "ko", ms=3, label="QP against KKT, action")
    ax.semilogy(x, [max(float(r["kktMaxRes"]), 1e-17) for r in rows], "k^", ms=3, mfc="w", label="KKT residual")
    ax.axhline(1e-6, color="k", lw=.7, ls="--")
    ax.text(80, 1.3e-6, "action tolerance", ha="right", va="bottom", fontsize=7.5)
    ax.axhline(1e-8, color="k", lw=.7, ls=":")
    ax.text(80, 1.3e-8, "residual tolerance", ha="right", va="bottom", fontsize=7.5)
    ax.set_ylim(1e-17, 1e-4)
    ax.set_xlabel("Random test case")
    ax.set_ylabel("Largest error")
    ax.legend(loc="upper center", bbox_to_anchor=(.5, 1.2), ncol=2, fontsize=8)
    save(fig, "agreement")


for draw in (weights, fixture, kpi, runtime, extra, agreement):
    draw()
print("figures written to", OUT)
