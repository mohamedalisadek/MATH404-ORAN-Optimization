# Optimization-Based Conflict Resolution for Open RAN xApps

**A Comparative Study of Linear and Quadratic Programming**  
*MATH 404: Linear and Nonlinear Programming · University of Science and Technology, Zewail City · Fall 2026*  
*Instructor: Professor Ahmed Abdelsamea*

[![Final Report](https://img.shields.io/badge/Final_Report-39_Pages_(PDF)-1B4F72)](Final_Report/MATH404_Final_Report.pdf)
[![MATLAB](https://img.shields.io/badge/Verified-MATLAB_R2024b_%26_R2026a-148F77)](knowledge_base/reports/Final_Integration_Verification.md)
[![Runs](https://img.shields.io/badge/Verified_Runs-9%2C540_(0_Failures)-CA6F1E)](knowledge_base/reports/Comparison.md)

---

## Overview

In multi-vendor 5G Open RAN deployments, independent **xApps** running on the Near-Real-Time RIC propose conflicting transmit powers and bandwidth shares while keeping their internal objectives proprietary. We formulate a strictly **black-box conflict arbiter** that observes only xApp proposals, operator weights, physical limits (`C1–C5`), and the previous executed action—comparing **weighted $\ell_1$ Linear Programming (LP)** against **pure weighted $\ell_2^2$ Quadratic Programming (QP)** using both MATLAB routines and exact, toolbox-free analytical solvers.

> **Core finding:** Once disjoint per-cell budget structure is exploited analytically, **both LP (`0.30–0.44 ms`) and QP (`0.17–0.21 ms`) solve in under `0.5 ms`**. Choosing between them is a risk-profile decision rather than a speed trade-off: **LP** enforces strict healthy-range containment below $\alpha = 0.5$ (`0.000` excursion across 720 fault runs) at the cost of a breakdown cliff above `0.5`, tie-rule fault memory at `0.5`, and ~5% lower congestion throughput (91% explained by ~10% unassigned bandwidth); **QP** delivers smooth, unique, full-band utilization (`1.00`) while remaining proportionally sensitive to every faulty request.

---

## Key Verified Results

| Formulation | Solver | Median Time *(M=1..3, K=3..15)* | Worst 6-Fault Shift *(Heavy / Light)* | Healthy-Range Excursion | Clean Served *(M=1 Heavy)* |
|---|---|---:|---:|---:|---:|
| **LP ($\ell_1$)** | `linprog` (3-stage epigraph) | 9.60 – 24.82 ms | 0.226 / 0.187 | **0.000** *(720/720 runs)* | 1.680 Mbit/s *(90% band)* |
| **LP ($\ell_1$)** | `solve_lp_price` *(exact duality)* | **0.30 – 0.44 ms** | 0.226 / 0.187 | **0.000** *(720/720 runs)* | 1.680 Mbit/s *(90% band)* |
| **QP ($\ell_2^2$)** | `quadprog` *(dense $H$, tol $10^{-14}$)* | 1.94 – 2.07 ms | 0.302 / 0.207 | up to 0.058 / 0.150 | **1.767 Mbit/s** *(100% band)* |
| **QP ($\ell_2^2$)** | `solve_kkt` *(exact clipping/bisection)* | **0.17 – 0.21 ms** | 0.302 / 0.207 | up to 0.058 / 0.150 | **1.767 Mbit/s** *(100% band)* |

*Zero solver failures and zero fallbacks across **2,820 main runs** (2.28M steps) + **6,720 supplementary runs**; maximum constraint violation $1.1 \times 10^{-14}$.*

---

## Visual Highlights

### 1. Closed-Loop Fault-Weight Sweep ($\alpha = 0.5$ Breakdown Cliff)
*LP stays flat below $\alpha = 0.5$ and snaps to the faulty xApp above $0.5$ (with $25\times$ tie-rule fault memory at exactly $0.5$ under congestion); QP shifts smoothly everywhere.*

![Peak deviation against faulty xApp weight under congestion and light traffic](Final_Report/figures/readme/weights.png)

### 2. Bidirectional 6-Fault Robustness Across All xApps (6,720 Runs)
*Across all six extreme faults (`1` and `0` on Throughput, Energy, and Fairness), LP has a smaller worst-case shift than QP in 30/30 seeds with the project's weights and never exits the healthy request interval (`0.000`).*

![Peak deviation for one-step faults of each xApp in both directions](Final_Report/figures/readme/extra_faults.png)

### 3. Clean Wireless Performance Under Congestion
*LP has the lowest control churn (TV) and highest Jain fairness, while QP serves 4.9–5.5% more traffic because LP leaves ~10% of the band unassigned (`lp_fill` recovers 91% of that gap).*

![Clean wireless KPIs under congestion for 1 and 3 cells](Final_Report/figures/readme/kpi.png)

### 4. QP–KKT Precision Fix (`1.5e-6 → 5.6e-9`) & Isolated Full-Loop Timing
*Every step stays well below the 100 ms Near-RT RIC interval (`0/120,000` misses); analytical solvers cut latency by 10–55× without the Optimization Toolbox.*

![QP vs KKT discrepancy before/after fix and isolated full-loop step timing](oran_blackbox_arbiter/results/verification/verification_summary.png)

---

## Practical Implications & Operator Decision Matrix

- **Structure beats generic solvers:** Exploiting disjoint per-cell budgets makes both LP (`solve_lp_price`) and QP (`solve_kkt`) self-certifying and `< 0.5 ms`, eliminating solver latency as a barrier to $\ell_1$.
- **Tie-breaking alters closed-loop physics:** At $\alpha = 0.5$, LP's minimum-movement tie rule creates persistent fault memory ($25\times$ higher mean deviation under congestion than a single step).
- **The cost of strict KPI-blindness:** Minimizing action-space disagreement gives zero reward for allocating slack bandwidth; `lp_fill` proves idle spectrum drives 91% of LP's congestion throughput shortfall.
- **Layered O-RAN role:** A sub-millisecond black-box convex arbiter is ideal as the vendor-agnostic **inner-loop direct-conflict & safety layer**, complemented at slower timescales by profiling/GNN/KPI supervisors (PACIFISTA, QACM, xTRUCE, GRAPHICA) for indirect conflicts.

| Deployment Priority / Regime | Recommended Arbiter | Evidence-Backed Rationale | Key Operational Guardrail |
|---|---|---|---|
| Untrusted third-party xApps / fault containment | **LP (`solve_lp_price`)** | `0.000` healthy-range excursion (720 runs); smaller worst-case shift than QP (`0.226` vs `0.302` heavy, `0.187` vs `0.207` light) & lowest TV | Enforce strict weight governance ($\alpha < 0.5$; avoid $\alpha = 0.5$) |
| Trusted xApps & peak congestion throughput | **QP (`solve_kkt`)** | Full band utilization (`1.00`), 4.9–5.5% higher served traffic, unique smooth response | Every faulty or biased request pulls proportionally |
| Single primary xApp requires $w \ge 0.5$ | **QP (`solve_kkt`)** | Smooth sensitivity without LP's sharp cliff above `0.5` | Monitor high-weight xApp for silent drift |
| Lightweight edge RIC (no solver toolbox) | **Either analytical solver** | Both run in `0.17–0.44 ms` with runtime duality/KKT self-certification | Requires disjoint per-cell power & bandwidth budgets |
| Coupled constraints (e.g., PSD limit $p/s \le c$) | **General LP / QP** | Disjoint block separability breaks; `linprog`/`quadprog` handle arbitrary linear couplings | Budget higher runtime & tighter tolerances |

---

## Quick Start (MATLAB)

Run from `oran_blackbox_arbiter/`:

```matlab
addpath('core','lp','qp','radio','experiments','tests')
test_A; test_B; test_B(@solve_lp_price); test_C; test_D; test_integration; test_comparison
main                  % Reference 1-cell fixture (LP, QP, KKT, Priority, Average)
```

---

## Repository & Documentation

- **[Final Technical Report (PDF, 39 pages)](Final_Report/MATH404_Final_Report.pdf)** · [LaTeX Source & Figures](Final_Report/)
- **[Knowledge Base Index](knowledge_base/README.md)** · [Final Integration Verification Report](knowledge_base/reports/Final_Integration_Verification.md)
- **Module Reports:** [Member A (System & Experiments)](knowledge_base/reports/A.md) · [Member B (LP & Robustness)](knowledge_base/reports/B.md) · [Member C (Pure QP & KKT)](knowledge_base/reports/C.md) · [Member D (Wireless Model)](knowledge_base/reports/D.md) · [Bonus Comparison Study](knowledge_base/reports/Comparison.md)
- **Source & Verified Outputs:** [`oran_blackbox_arbiter/`](oran_blackbox_arbiter/) (`core/`, `lp/`, `qp/`, `radio/`, `experiments/`, `tests/`, `results/`)

---

## Team (CIE — University of Science and Technology, Zewail City)

Mohammed Ali (`202200594`) · Marwan Bassem (`202200776`) · Mohammed Ashraf (`202200595`) · Ahmed Amgad (`202200393`) · Ahmed Essam (`202301992`)
