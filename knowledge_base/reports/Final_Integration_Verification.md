# Final Integration Verification Report

**Project:** MATH 404 — Black-Box Conflict Resolution for Multi-Vendor xApps in 5G Open RAN  
**Baseline Commit:** `6038bc7d467459acc6d5f471ca30b8ef92811fd2` (`origin/main`, with PR #2 head `1eccba25f87e5e5cd8dcb42db60b4a348058ebe6` verified as ancestor)  
**Verification Branch:** `final-integration-verification`  
**Verification Scope:** Active Pure-QP vs. LP framework (`cfg.enableMILP = false`, hard slew constraints retained, no movement/smoothing term $\rho$ in QP objective).  
**Final Technical Report & Slides:** Left separate (not part of this verification PR).

---

## 1. Environment & Reproduction Commands

| Item | Verified Value |
|---|---|
| Operating System | Microsoft Windows 11 Pro (`10.0.26300`) |
| CPU / RAM | Intel Core i5-10500H @ 2.50 GHz / 15.78 GB RAM |
| MATLAB Release | `26.1.0.3312084 (R2026a) Update 4` |
| Toolbox | Optimization Toolbox `26.1 ((R2026a))` (`linprog`, `intlinprog`, `quadprog`) |
| Python (for preserved C check) | `3.12.12`, NumPy `2.4.1`, SciPy `1.17.0` |

All verification logs and compact outputs are stored separately under `oran_blackbox_arbiter/results/verification/` without overwriting original `results/{A,B,C,D}/` evidence:

```matlab
% From oran_blackbox_arbiter/
addpath('core','lp','qp','radio','tests')
test_A; test_B; test_C; test_D; test_integration
main
main('pilot')
addpath('results/A'); check_qp_precision
main('full','scaling','results/verification/scaling')
main('full','weights','results/verification/weights')
addpath('results/verification')
verify_full_loop_and_metrics
verify_traces_and_c_postfix
```

---

## 2. Independent Test Reproduction (Baseline & Post-Fix)

Both the baseline checkout (`6038bc7`) and the post-fix code passed every unit and integration test suite in fresh MATLAB R2026a sessions:

| Command / Suite | Baseline (`6038bc7`) | Post-Fix (`solve_qp.m`) | Evidence Log |
|---|---:|---:|---|
| `test_A` (`test_A1..test_A6`) | PASS (6/6) | PASS (6/6) | `results/verification/test_log.txt`, `after_fix_test_log.txt` |
| `test_B` (9 groups) | PASS (9/9) | PASS (9/9) | `results/verification/test_log.txt`, `after_fix_test_log.txt` |
| `test_C` (8 fixed + 80 random) | PASS (88/88, max gap `1.865e-9`) | PASS (88/88, max gap `5.093e-12`) | `results/verification/c_postfix_cases.csv` |
| `test_D` (7 groups) | PASS (7/7) | PASS (7/7) | `results/verification/test_log.txt`, `after_fix_test_log.txt` |
| `test_integration` | PASS | PASS | `results/verification/test_log.txt`, `after_fix_test_log.txt` |
| `main` (`single` fixture) | PASS | PASS | `results/verification/after_fix_test_log.txt` |
| `main('pilot')` (4 jobs, 21k steps) | PASS (`0` fallbacks, `101 s`) | PASS (`0` fallbacks, `75.34 s`, max QP–KKT `1.435e-12`) | `results/verification/pilot_baseline_log.txt`, `weights_and_pilot_log.txt` |

### Reference Fixture Values Verified
- **LP (`solve_lp`):** normalized `[0.4; 0.2; 0.5; 0.3]`, cost `Jabs = 0.720`, physical `[15 W; 10 W; 0.50; 0.30]`, radio `energy_J = 10 J`, `bitsPerJ = 12000`.
- **Pure QP & KKT (`solve_qp`, `solve_kkt`):** normalized `[0.57; 0.35; 0.595; 0.335]`, cost `Jsq = 0.25135`, physical `[19.25 W; 13.75 W; 0.595; 0.335]`, `bitsPerJ = 10345`.
- **Baselines (`priority`, `average`):** projected onto the identical `cfg.con` constraints via C's `project_blocks`, matching `[1; 0.2; 0.8; 0.2]` and `[8/15; 0.4; 17/30; 11/30]` within `1e-14`.

---

## 3. QP–KKT Precision Investigation & Minimal Fix

### 3.1 Root Cause of the Two Baseline Exceptions
Auditing the 24 original summary CSVs (`results/A/full/`, `2,820` rows, `564` QP–KKT pairs) confirmed `562/564` pairs were `< 1e-6`, with two exceptions at `M = 3, K = 15, congestion clean`:
- **Seed 2 (step `t = 243`):** `max|X_qp - X_kkt| = 1.478131e-06` (`|J_qp - J_kkt| = 5.805e-12`)
- **Seed 3 (step `t = 142`):** `max|X_qp - X_kkt| = 1.498852e-06` (`|J_qp - J_kkt| = 4.427e-12`)

Running `results/verification/investigate_qp_precision.m` established three facts:
1. **Local solver tolerance, not trajectory drift:** Immediately prior to the worst step (`t = 243` / `t = 142`), `max|prev_qp - prev_kkt|` was only `1.992e-12` (seed 2) and `7.822e-13` (seed 3). Replaying from KKT's exact history reproduced the exact `1.478e-06` and `1.499e-06` gaps.
2. **Numerical mechanism:** On both steps, cell-3 power budget barely binds (`theta_3 = 2.602e-07` at seed 2 `t=243`; `0.002734` at seed 3 `t=142`, box slacks `>= 0.275`). With sparse `H = 2*speye(d)` and `OptimalityTolerance = 1e-12`, MATLAB's `interior-point-convex` `quadprog` stopped after `13` iterations with complementarity `1.028e-11` (`stationarity = 8.98e-17`) and objective gap $\Delta J \approx 5.8 \times 10^{-12}$. Because $H = 2I_d$ has curvature $2$, an objective tolerance $\Delta J \approx 5 \times 10^{-12}$ permits coordinate error $\|\Delta x\|_\infty \sim \sqrt{\Delta J / 2} \approx 1.5 \times 10^{-6}$.
3. **Dense vs. sparse `quadprog` comparison on the exact worst-step inputs:**

| Candidate Configuration | Seed 2 (`t=243`) `|x - kkt|` | Seed 3 (`t=142`) `|x - kkt|` | Seed 2 / 3 `|J - J_kkt|` |
|---|---:|---:|---:|
| Baseline: `2*speye(d)`, `OptTol=1e-12` | `1.478e-06` | `1.499e-06` | `5.805e-12` / `4.427e-12` |
| Dense `2*eye(d)`, `OptTol=1e-12` | `3.486e-07` | `3.662e-07` | `4.071e-13` / `7.461e-14` |
| Sparse `2*speye(d)`, `OptTol=1e-14, StepTol=1e-14` | `1.199e-07` | `1.352e-07` | `4.374e-14` / `1.545e-13` |
| **Dense `2*eye(d)`, `OptTol=1e-14, StepTol=1e-14` (Chosen)** | **`3.073e-09`** | **`5.582e-09`** | **`1.956e-13` / `1.935e-13`** |
| `active-set` (`x0 = u_prev`, dense) | `3.790e-13` | `7.471e-13` | `1.988e-13` / `1.936e-13` |

### 3.2 Applied Fix & Before/After Validation
Updated `oran_blackbox_arbiter/qp/solve_qp.m` (lines 35–46 only) to pass dense `H = 2.0 * eye(d)` (`d <= 12` in all scenarios) with `'OptimalityTolerance', 1e-14`, `'StepTolerance', 1e-14`, and `'ConstraintTolerance', 1e-12`. `solve_qp.m` remains completely independent of `project_blocks.m` and `solve_kkt.m`, preserving the API, validation, multipliers, and objective calculation.

| Validation Set | Before Fix (`max |X_qp - X_kkt|`) | After Fix (`max |X_qp - X_kkt|`) | Pairs > `1e-6` |
|---|---:|---:|---:|
| `check_qp_precision` (Seed 2 `t=243` / Seed 3 `t=142`) | `1.48e-06` / `1.50e-06` | **`3.07e-09` / `5.58e-09`** | `0 / 2` |
| `test_C` (80 random multi-cell cases, seed `20261223`) | `1.865e-09` | **`5.093e-12`** | `0 / 80` |
| Regenerated `scaling` (8 sizes × 3 seeds = 24 pairs) | `1.499e-06` (`2` fails) | **`5.582e-09`** | **`0 / 24`** |
| Regenerated `weights` (12 jobs × 10 seeds = 120 pairs) | `1.818e-10` | **`9.831e-13`** | **`0 / 120`** |
| Post-fix `pilot` (42 pairs across `M=1,3`) | `—` | **`1.435e-12`** | **`0 / 42`** |

All `186` post-fix regenerated QP–KKT pairs (and `80` `test_C` cases) pass `1e-6` with zero fallbacks (`maxViolation <= 1.132e-14`).

![Before/after QP-KKT discrepancy and isolated loop timings](../../oran_blackbox_arbiter/results/verification/verification_summary.png)

---

## 4. Isolated Timing Verification (Solver & Full In-Loop Step Time)

Ran `verify_full_loop_and_metrics` in a single isolated MATLAB R2026a process (`120,000` controller steps across `M in {1,3}`, `K in {3,5,10,15}`, `T=1000`, seeds `1..3`, after 50 untimed warm-up steps per size/method) alongside `main('full','scaling','results/verification/scaling')` (`348.45 s` wall-clock). Both **solver `runtime_ms`** and **complete step `loop_ms`** (constraint assembly, xApp proposal, solve, `check_action`, `to_physical`, `evaluate_radio`) are saved in `results/verification/loop_timing_per_seed.csv` (`120` rows) and `loop_timing_pooled.csv` (`40` rows, `n = 3,000` steps per cell).

### Pooled Percentiles (`n = 3,000` steps per `(M, K, method)`, 100 ms controller limit)

| `M, K` | LP Solver Med / p99 (ms) | LP Loop Med / p99 / Max (ms) | QP Solver Med / p99 (ms) | QP Loop Med / p99 / Max (ms) | KKT Loop Med / p99 / Max (ms) | Missed (`>100 ms`) |
|---|---:|---:|---:|---:|---:|---:|
| `1, 3` | `7.02 / 9.95` | `7.39 / 10.43 / 25.61` | `1.46 / 2.21` | `1.90 / 2.81 / 5.24` | `0.32 / 0.44 / 0.71` | `0` |
| `1, 5` | `7.58 / 10.60` | `7.97 / 11.16 / 28.44` | `1.51 / 2.26` | `1.97 / 2.84 / 3.72` | `0.32 / 0.54 / 0.87` | `0` |
| `1, 10` | `8.20 / 9.65` | `8.59 / 10.08 / 13.69` | `1.51 / 2.18` | `1.97 / 2.78 / 4.24` | `0.33 / 0.44 / 1.15` | `0` |
| `1, 15` | `8.86 / 10.79` | `9.26 / 11.26 / 17.14` | `1.48 / 2.00` | `1.93 / 2.64 / 4.14` | `0.33 / 0.45 / 1.63` | `0` |
| `3, 3` | `8.43 / 10.72` | `8.85 / 11.17 / 16.62` | `1.54 / 2.13` | `2.01 / 2.75 / 4.66` | `0.37 / 0.54 / 2.46` | `0` |
| `3, 5` | `9.27 / 11.11` | `9.69 / 11.60 / 14.48` | `1.59 / 2.14` | `2.08 / 2.77 / 3.79` | `0.38 / 0.48 / 1.07` | `0` |
| `3, 10` | `11.46 / 14.09` | `11.89 / 14.56 / 19.72` | `1.62 / 2.45` | `2.11 / 3.10 / 5.02` | `0.38 / 0.52 / 1.78` | `0` |
| `3, 15` | `13.09 / 15.26` | `13.54 / 15.75 / 26.28` | `1.54 / 2.35` | `2.03 / 3.00 / 5.27` | `0.40 / 0.50 / 0.73` | `0` |

- **Per-seed consistency (`loop_timing_per_seed.csv`):** Across all `3` seeds at `M=3, K=15`, LP `loopP99Ms` is `15.26 / 15.58 / 16.17 ms` (`max = 26.28 ms`), QP `loopP99Ms` is `3.37 / 2.85 / 2.89 ms` (`max = 5.27 ms`), and KKT `loopP99Ms` is `0.54 / 0.50 / 0.47 ms` (`max = 0.73 ms`). Tightening `quadprog` tolerances to `1e-14` added no throughput penalty (`QP` loop median stayed `~2.0 ms`, `0` misses).
- **Important scope note:** `loop_ms` measures MATLAB in-loop step time on an idle Windows 11 laptop, not E2 transport or OS real-time scheduling. The original `results/A/scaling_run1/` (`81 ms` peak) and the **18 historical solver deadline misses** in non-scaling shared-PC runs (`17` LP, `1` QP in `results/A/full/base` & `light`, peak `p99 = 106.17 ms` at `M3_K3` seed 12) remain preserved and disclosed.

---

## 5. Cross-Validation of Arbitration & Network Metrics

- **Raw-to-summary consistency (`audit_raw_vs_summary.py`):** Recomputing `TV`, `meanJabs`, `meanJsq`, `servedMean_bps`, `medianMs`, and `maxViolation` directly from regenerated `runs.csv` across `scaling/M3K15`, `weights/congestion_w0.5`, `weights/light_w0.49`, and `pilot/M3K3_congestion` (`175` runs) matched `summary.csv` to machine/CSV-rounding precision (`max diff <= 9.4e-17` for `TV`, `<= 6.5e-9` for `servedMean_bps`).
- **Deterministic agreement (`weights` before vs. after `solve_qp` fix):** Across all `600` rows of `weights`, regenerated metrics matched the historical `results/A/full/weights/` summaries within `<= 6.99e-13` (`meanDeviation`, `stepDeviation`), `<= 6.99e-11` (`peakDeviation`), `<= 1.07e-11` (`TV`), and `<= 4.84e-5` (`servedMean_bps`).
- **Trace & baseline parity (`verify_traces_and_c_postfix.m`):** Confirmed stored `traces` in `runs.mat` replay identical trajectories (`diff = 0.000e+00`), clean and fault runs share identical external traces, and both baselines invoke `project_blocks` on the identical `cfg.con` bounds.
- **Bandwidth & demand-step nuances verified:** On regenerated clean congestion `pilot` runs (`T=100`, `3` seeds), LP yields mean `allocatedMean = 0.9023` (`~90%`) vs `1.0000` (`100%`) for QP/KKT/Average/Priority, explaining LP's lower served throughput and higher Jain index under congestion. Across all `30` `demand` rows in `pilot`, `responseSteps` is `0` for every method (meaning the action stayed within `0.05` of its final-20% mean immediately upon the $3\times$ step — confirming `responseSteps` is non-discriminating under this step magnitude and hard slew setup, not instant real-world adaptation). The LP 50%-weight robustness bound holds strictly for $\alpha < 0.5$ when healthy apps agree on a feasible target, bounded by tie-break tolerance (`1e-8`).

---

## 6. Coverage, Remaining Scope & Limitations

- **Regenerated after `solve_qp.m` fix:** All 5 test suites (`test_A..D`, `test_integration`), `main`, `main('pilot')` (`21,000` steps), full `scaling` (`120,000` steps), full `weights` (`60,000` primary + `120,000` clean/replay steps), isolated `verify_full_loop_and_metrics` (`120,000` steps with full `loop_ms`), and `test_C` (`88` cases) — **~441,000 verified controller steps, `0` failures, `0` fallbacks**.
- **Historical runs cross-checked from saved CSVs (not re-executed post-fix):** `base1`, `base3`, `light1`, and `light3` (`2,100,000` steps in `results/A/full/`, projected `~86 min` on this CPU). In the saved baseline summaries, all `426` QP–KKT pairs in `base`/`light` were already `< 7.72e-07`, and our post-fix `weights` + `pilot` reruns confirmed deterministic metrics change by `< 5e-5` bit/s (`< 1e-11` normalized). Should an archival post-fix full-grid regeneration be desired later, run `main('full','base1')`..`light3` followed by `main('full','plot')`.
- **Simulation boundaries:** Wireless metrics reflect the synthetic contiguous-share Shannon model of Member D, not calibrated 3GPP propagation or hardware E2 latency.

---

## 7. Credits & AI Assistance Disclosure

- **Original member implementations (preserved & credited):** Member A (`core/`, `main.m`, `results/A/`), Member B (`lp/`, `results/B/`), Member C (`qp/`, `results/C/`), and Member D (`radio/`, `results/D/`).
- **AI assistance:** Earlier consolidated KKT derivations and Python verification (`verify_pure_qp_kkt.py`) were assisted by ChatGPT/Codex (documented in `MATH404_C_Pure_QP_Analytical_Verification.md`). Independent MATLAB R2026a execution, root-cause diagnosis of `solve_qp.m`, dense-Hessian `1e-14` tolerance patch, isolated `loop_ms` benchmarking (`verify_full_loop_and_metrics.m`), raw CSV/MAT cross-checks, and documentation reconciliation on branch `final-integration-verification` were executed by Antigravity.
