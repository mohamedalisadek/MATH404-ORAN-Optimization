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

> **Core takeaway:** Once disjoint per-cell budget structure is exploited analytically, **both LP (`0.30–0.44 ms`) and QP (`0.17–0.21 ms`) solve in under `0.5 ms`**. The choice is a risk-profile decision: **LP** guarantees strict containment inside the healthy request range below $\alpha = 0.5$ (`0.000` excursion across 720 fault runs) at the cost of a breakdown cliff above `0.5` and ~5% lower congestion throughput (91% caused by ~10% unassigned bandwidth), whereas **QP** provides smooth, unique, full-band utilization (`1.00`) while responding proportionally to every faulty request.

---

## Key Verified Results

| Formulation | Solver | Median Time *(M=1..3, K=3..15)* | Worst 6-Fault Shift *(Heavy / Light)* | Healthy-Range Excursion | Clean Served *(M=1 Heavy)* |
|---|---|---:|---:|---:|---:|
| **LP ($\ell_1$)** | `linprog` (3-stage epigraph) | 9.60 – 24.82 ms | 0.226 / 0.187 | **0.000** *(720/720 runs)* | 1.680 Mbit/s *(90% band)* |
| **LP ($\ell_1$)** | `solve_lp_price` *(exact duality)* | **0.30 – 0.44 ms** | 0.226 / 0.187 | **0.000** *(720/720 runs)* | 1.680 Mbit/s *(90% band)* |
| **QP ($\ell_2^2$)** | `quadprog` *(dense $H$, tol $10^{-14}$)* | 1.94 – 2.07 ms | 0.302 / 0.207 | up to 0.058 / 0.151 | **1.767 Mbit/s** *(100% band)* |
| **QP ($\ell_2^2$)** | `solve_kkt` *(exact clipping/bisection)* | **0.17 – 0.21 ms** | 0.302 / 0.207 | up to 0.058 / 0.151 | **1.767 Mbit/s** *(100% band)* |

*Zero solver failures and zero fallbacks across **2,820 main runs** (2.28M steps) + **6,720 supplementary runs**; maximum constraint violation $1.1 \times 10^{-14}$.*

---

## Visual Highlights

### 1. Sharp $\alpha = 0.5$ Robustness Threshold (Theory vs. Measured)
![Theoretical and measured LP vs QP fault-weight sweep](oran_blackbox_arbiter/results/B/fault_sweep.png)

### 2. Closed-Loop Fault-Weight Sweep & Tie-Rule Memory at $\alpha = 0.5$
![Closed-loop and single-step deviation against faulty xApp weight](oran_blackbox_arbiter/results/A/full/weights.png)

### 3. QP–KKT Precision Fix (`1.5e-6 → 5.6e-9`) & Isolated Full-Loop Step Timing
![QP vs KKT action discrepancy before/after fix and isolated loop timing](oran_blackbox_arbiter/results/verification/verification_summary.png)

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
