import glob
import os
import pandas as pd
import numpy as np

ROOT = r"D:\_Zewail\Optimization\project\MATH404_Team_Pack_v2\oran_blackbox_arbiter"

def audit_folder(label, base_dir):
    sum_files = sorted(glob.glob(os.path.join(base_dir, "**", "summary.csv"), recursive=True))
    fail_files = sorted(glob.glob(os.path.join(base_dir, "**", "failures.csv"), recursive=True))
    df = pd.concat([pd.read_csv(f) for f in sum_files], ignore_index=True)
    fail_rows = sum(len(pd.read_csv(f)) for f in fail_files)
    qp = df[df["method"] == "qp"]
    print(f"=== {label} ===")
    print(f"  summary files: {len(sum_files)}, rows: {len(df)}, total requested steps: {int(df['T'].sum())}")
    print(f"  failure files: {len(fail_files)}, failure rows: {fail_rows}")
    print(f"  non-ok status: {(df['status'] != 'ok').sum()}, fallbacks: {int(df['fallbackCount'].sum())}, incomplete ties: {int(df['incompleteCount'].sum())}, nanCount: {int(df['nanCount'].sum())}")
    print(f"  maxViolation: {df['maxViolation'].max():.15g}")
    print(f"  qpKktMaxDiff non-NaN pairs: {qp['qpKktMaxDiff'].notna().sum()}, >1e-6: {(qp['qpKktMaxDiff'] > 1e-6).sum()}, max: {qp['qpKktMaxDiff'].max():.15g}")
    exc = qp[qp["qpKktMaxDiff"] > 1e-6]
    if len(exc) > 0:
        print("  qpKktMaxDiff > 1e-6 rows:")
        print(exc[["run_id", "M", "K", "seed", "scenario", "qpKktMaxDiff"]].to_string(index=False))
    missed_rows = df[df["missedFraction"] > 0]
    if len(missed_rows) > 0:
        total_missed = int((missed_rows["missedFraction"] * missed_rows["T"]).round().sum())
        print(f"  rows with missedFraction > 0: {len(missed_rows)} (~{total_missed} missed solver steps):")
        print(missed_rows[["run_id", "method", "T", "missedFraction", "p99Ms"]].to_string(index=False))
    else:
        print("  rows with missedFraction > 0: 0")
    return df

df_orig = audit_folder("ORIGINAL results/A/full", os.path.join(ROOT, "results", "A", "full"))
df_scal = audit_folder("REGENERATED results/verification/scaling", os.path.join(ROOT, "results", "verification", "scaling"))
df_wgt  = audit_folder("REGENERATED results/verification/weights", os.path.join(ROOT, "results", "verification", "weights"))
df_pil  = audit_folder("POST-FIX results/A/pilot", os.path.join(ROOT, "results", "A", "pilot"))

# Cross-compare regenerated weights against original weights (exact same deterministic metrics except runtime)
orig_w_files = sorted(glob.glob(os.path.join(ROOT, "results", "A", "full", "weights", "**", "summary.csv"), recursive=True))
new_w_files  = sorted(glob.glob(os.path.join(ROOT, "results", "verification", "weights", "**", "summary.csv"), recursive=True))
df_ow = pd.concat([pd.read_csv(f) for f in orig_w_files], ignore_index=True).sort_values(["run_id"]).reset_index(drop=True)
df_nw = pd.concat([pd.read_csv(f) for f in new_w_files], ignore_index=True).sort_values(["run_id"]).reset_index(drop=True)
assert (df_ow["run_id"] == df_nw["run_id"]).all()
print("\n=== WEIGHTS REGENERATED vs ORIGINAL (Deterministic Metric Agreement) ===")
for col in ["meanDeviation", "peakDeviation", "TV", "stepDeviation", "bitsPerJ", "servedMean_bps", "demandSatisfaction", "jain", "meanJabs", "meanJsq"]:
    diff = (df_ow[col] - df_nw[col]).abs().max()
    print(f"  max |{col}| diff = {diff:.3e}")

# Verify regenerated scaling M3K15 qpKktMaxDiff specifically
print("\n=== REGENERATED SCALING M=3, K=15 QP-KKT CHECK ===")
print(df_scal[(df_scal["M"] == 3) & (df_scal["K"] == 15) & (df_scal["method"] == "qp")][["run_id", "seed", "qpKktMaxDiff", "maxViolation", "medianMs", "p95Ms", "p99Ms", "loopMedianMs"]].to_string(index=False))

# Print pooled scaling timing summary (median across 3 seeds, and max p99 across 3 seeds)
print("\n=== REGENERATED SCALING TIMING TABLE (mean of 3 seeds, solver & loopMedianMs) ===")
tbl = df_scal.groupby(["M", "K", "method"])[["medianMs", "p95Ms", "p99Ms", "loopMedianMs", "missedFraction"]].mean().round(4)
print(tbl.to_string())
