import glob
import os
import pandas as pd
import numpy as np

ROOT = r"D:\_Zewail\Optimization\project\MATH404_Team_Pack_v2\oran_blackbox_arbiter"

# 1. Print full pooled loop_ms + solver runtime_ms table
tp = pd.read_csv(os.path.join(ROOT, "results", "verification", "loop_timing_pooled.csv"))
ts = pd.read_csv(os.path.join(ROOT, "results", "verification", "loop_timing_per_seed.csv"))
print("=== POOLED SOLVER & FULL-LOOP TIMING (3,000 steps per cell, 100 ms limit) ===")
print(tp.to_string(index=False))
print(f"\nPer-seed rows: {len(ts)}, solverMissed>0: {(ts['solverMissedFrac']>0).sum()}, loopMissed>0: {(ts['loopMissedFrac']>0).sum()}")
print(f"Max per-seed p99 loop_ms: LP={ts[ts.method=='lp']['loopP99Ms'].max():.3f}, QP={ts[ts.method=='qp']['loopP99Ms'].max():.3f}, KKT={ts[ts.method=='kkt']['loopP99Ms'].max():.3f}")

# 2. Recompute summary metrics directly from raw runs.csv in weights/congestion_w0.5 and scaling/M3K15
def check_raw_vs_summary(job_dir):
    runs = pd.read_csv(os.path.join(job_dir, "runs.csv"))
    summ = pd.read_csv(os.path.join(job_dir, "summary.csv"))
    max_diffs = {"TV": 0.0, "meanJabs": 0.0, "meanJsq": 0.0, "servedMean_bps": 0.0, "medianMs": 0.0, "maxViolation": 0.0, "allocMean_std": 0.0}
    for _, row in summ.iterrows():
        sub = runs[runs["run_id"] == row["run_id"]]
        assert len(sub) == row["T"], f"Length mismatch for {row['run_id']}"
        max_diffs["meanJabs"] = max(max_diffs["meanJabs"], abs(sub["Jabs"].mean() - row["meanJabs"]))
        max_diffs["meanJsq"]  = max(max_diffs["meanJsq"],  abs(sub["Jsq"].mean()  - row["meanJsq"]))
        max_diffs["servedMean_bps"] = max(max_diffs["servedMean_bps"], abs(sub["served_bps_total"].mean() - row["servedMean_bps"]))
        max_diffs["medianMs"] = max(max_diffs["medianMs"], abs(sub["runtime_ms"].median() - row["medianMs"]))
        max_diffs["maxViolation"] = max(max_diffs["maxViolation"], abs(sub["maxViolation"].max() - row["maxViolation"]))
        if row["T"] > 1:
            d = 2 * row["M"] * 2
            # TV uses step-to-step movement sum starting t >= 2; runs.csv 'movement' at t=1 is ||x_1 - u_0||_1, so slice t>=2
            tv_re = sub[sub["t"] >= 2]["movement"].sum() / ((row["T"] - 1) * d)
            max_diffs["TV"] = max(max_diffs["TV"], abs(tv_re - row["TV"]))
    print(f"\nRaw runs.csv vs summary.csv ({os.path.relpath(job_dir, ROOT)}): {len(summ)} runs checked")
    for k, v in max_diffs.items():
        print(f"  max |{k}| diff = {v:.3e}")

check_raw_vs_summary(os.path.join(ROOT, "results", "verification", "scaling", "scaling", "M3K15"))
check_raw_vs_summary(os.path.join(ROOT, "results", "verification", "weights", "weights", "congestion_w0.5"))
check_raw_vs_summary(os.path.join(ROOT, "results", "verification", "weights", "weights", "light_w0.49"))
check_raw_vs_summary(os.path.join(ROOT, "results", "A", "pilot", "M3K3_congestion"))

# 3. Check allocatedMean in regenerated scaling/M3K15 & M1K3 and weights
print("\n=== REGENERATED NETWORK & ARBITRATION CHECK (pilot M1K3 & M3K3 congestion, clean) ===")
for mdir in ["M1K3_congestion", "M3K3_congestion"]:
    r = pd.read_csv(os.path.join(ROOT, "results", "A", "pilot", mdir, "runs.csv"))
    s = pd.read_csv(os.path.join(ROOT, "results", "A", "pilot", mdir, "summary.csv"))
    rc = r[r["scenario"] == "clean"]
    sc = s[s["scenario"] == "clean"]
    m_alloc = rc.groupby("method")["allocatedMean"].mean()
    m_serv  = sc.groupby("method")[["servedMean_bps", "bitsPerJ", "demandSatisfaction", "jain", "responseSteps"]].mean()
    m_serv["allocatedMean"] = m_alloc
    print(f"\n-- {mdir} (clean, T=100, 3 seeds) --")
    print(m_serv.round(4).to_string())
