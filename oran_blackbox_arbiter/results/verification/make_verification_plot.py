"""Generate compact verification summary figure for Final_Integration_Verification.md."""
import glob
import os
import pandas as pd
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = r"D:\_Zewail\Optimization\project\MATH404_Team_Pack_v2\oran_blackbox_arbiter"
VER  = os.path.join(ROOT, "results", "verification")

# Load original scaling summaries vs regenerated scaling + pooled loop timings
orig_files = sorted(glob.glob(os.path.join(ROOT, "results", "A", "full", "scaling", "*", "summary.csv")))
new_files  = sorted(glob.glob(os.path.join(VER, "scaling", "scaling", "*", "summary.csv")))
df_orig = pd.concat([pd.read_csv(f) for f in orig_files], ignore_index=True)
df_new  = pd.concat([pd.read_csv(f) for f in new_files],  ignore_index=True)
tp      = pd.read_csv(os.path.join(VER, "loop_timing_pooled.csv"))

sizes = [(1,3), (1,5), (1,10), (1,15), (3,3), (3,5), (3,10), (3,15)]
labels = [f"M{m}\nK{k}" for m, k in sizes]
x = np.arange(len(sizes))

orig_qp_max = [df_orig[(df_orig.M==m)&(df_orig.K==k)&(df_orig.method=="qp")]["qpKktMaxDiff"].max() for m, k in sizes]
new_qp_max  = [df_new[(df_new.M==m)&(df_new.K==k)&(df_new.method=="qp")]["qpKktMaxDiff"].max() for m, k in sizes]

plt.rcParams.update({"font.size": 10, "figure.facecolor": "white", "axes.facecolor": "white"})
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(11.8, 4.4), dpi=200)

# Panel (a): Before vs After QP-KKT max action discrepancy
w = 0.36
ax1.bar(x - w/2, orig_qp_max, width=w, color="#FADBD8", edgecolor="#000000", linewidth=1.0, label="Baseline (sparse H, tol 1e-12)")
ax1.bar(x + w/2, new_qp_max,  width=w, color="#DCEBF7", edgecolor="#000000", linewidth=1.0, label="Fixed (dense H, tol 1e-14)")
ax1.axhline(1e-6, color="#B03A2E", linestyle="--", linewidth=1.4, label="Target tolerance (1e-6)")
ax1.set_yscale("log")
ax1.set_ylim(1e-13, 1e-5)
ax1.set_xticks(x)
ax1.set_xticklabels(labels)
ax1.set_ylabel(r"Max $\|X_{\mathrm{qp}} - X_{\mathrm{kkt}}\|_\infty$ across 3 seeds")
ax1.set_title("(a) QP vs. KKT Action Discrepancy Before & After Fix", fontweight="bold")
ax1.grid(True, which="major", axis="y", linestyle=":", alpha=0.6)
ax1.legend(loc="upper left", fontsize=8.5, frameon=True, edgecolor="#888888")

# Panel (b): Pooled solver vs full-loop timings (120,000 steps)
for meth, col, mk, lbl in [
    ("lp",  "#C0392B", "o", "LP (linprog)"),
    ("qp",  "#1F618D", "s", "Pure QP (quadprog)"),
    ("kkt", "#1E8449", "^", "KKT (project_blocks)")
]:
    sub = tp[tp.method == meth].set_index(["M", "K"]).loc[sizes]
    ax2.plot(x, sub["loopMedianMs"],   color=col, marker=mk, linestyle="-",  linewidth=1.6, label=f"{lbl} loop median")
    ax2.plot(x, sub["loopP99Ms"],      color=col, marker=mk, linestyle="--", linewidth=1.2, alpha=0.85, label=f"{lbl} loop p99")
    ax2.plot(x, sub["solverMedianMs"], color=col, linestyle=":", linewidth=1.2, alpha=0.7)

ax2.axhline(100.0, color="#000000", linestyle="-.", linewidth=1.3, label="Controller interval (100 ms)")
ax2.set_yscale("log")
ax2.set_ylim(0.05, 700)
ax2.set_xticks(x)
ax2.set_xticklabels(labels)
ax2.set_ylabel("Elapsed time per step (ms, log scale)")
ax2.set_title("(b) Isolated In-Loop Step Time (Pooled 3 Seeds, n=3,000)", fontweight="bold")
ax2.grid(True, which="major", axis="y", linestyle=":", alpha=0.6)
ax2.legend(loc="upper left", fontsize=7.5, ncol=2, frameon=True, edgecolor="#888888")

fig.tight_layout()
out_path = os.path.join(VER, "verification_summary.png")
fig.savefig(out_path, dpi=200, facecolor="white")
plt.close(fig)
print("Saved:", out_path)
