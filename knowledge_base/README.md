# MATH 404 | Open RAN · Team pack v2

## Start here

1. Read the [English technical report](../MATH404_Technical_Report_v2.pdf) or the [Egyptian Arabic explanation](MATH404_Explained_AR.md).
2. Review the [integration guide](MATH404_00_Integration.md) for function names, variable order, units and the common test case.
3. Assign owners using the [four-member plan](MATH404_Four_Member_Plan.md). Each owner can begin independently with the fixture in their guide.

| Owner | Guide | First handoff |
|---|---|---|
| A | [System and experiments](MATH404_A_System_Experiments.md) | [Integrated system, experiments and results](reports/A.md) |
| B | [LP and robustness](MATH404_B_LP_Robustness.md) | [Verified LP solver, robustness proof and tie tests](reports/B.md) |
| C | [QP and KKT](MATH404_C_QP_KKT.md) | [Verified Pure QP and analytical KKT](reports/C.md) |
| D | [Wireless simulation](MATH404_D_Wireless.md) | [Verified wireless evaluator and trace](reports/D.md) |

## Verified modules & final integration verification — December 24, 2026

All four modules (`core/`, `lp/`, `qp/`, `radio/`) are implemented, integrated, and independently reproduced in **MATLAB `26.1.0.3312084 (R2026a) Update 4` + Optimization Toolbox `26.1`**. See the [Final Integration Verification Report](reports/Final_Integration_Verification.md) for the complete independent audit, the dense-Hessian `1e-14` `solve_qp` fix resolving both `M=3, K=15` QP–KKT precision exceptions (`1.499e-6` -> `5.582e-9`), isolated `loop_ms` + solver timings across `120,000` steps (`0` misses), and exact post-fix coverage.

- **A — System integration & experiments:** [source](../oran_blackbox_arbiter/core/), [report](reports/A.md), [historical full results](../oran_blackbox_arbiter/results/A/full/), [independent verification artifacts](../oran_blackbox_arbiter/results/verification/).
- **B - LP / robustness:** [source](../oran_blackbox_arbiter/lp/), [implementation report and mathematical proof](reports/B.md), [results](../oran_blackbox_arbiter/results/B/). The recorded nine MATLAB test groups passed (reproduced in R2026a), including 100 exhaustive-grid cases, 80 random dual-optimum checks and 60 closed-loop steps. The shared fixture has action `[0.4; 0.2; 0.5; 0.3]` and cost `0.72`. The exact robustness guarantee is subject to the documented numerical tie tolerance in the implementation.
- **C — Pure QP / analytical KKT:** [source](../oran_blackbox_arbiter/qp/), [mathematical derivation and independent verification](MATH404_C_Pure_QP_Analytical_Verification.md), [implementation report](reports/C.md), [results](../oran_blackbox_arbiter/results/C/). Post-fix MATLAB tests pass 8 deterministic cases and 80 random multicell cases with max QP–KKT discrepancy `5.093e-12` (prior baseline `1.8647e-9`).
- **D — wireless simulation:** [source](../oran_blackbox_arbiter/radio/), [implementation report](reports/D.md), [results](../oran_blackbox_arbiter/results/D/). Seven standalone test groups passed; the fixed-action three-cell demonstration saved 120 evaluation rows. Fixed-action results are not an LP/QP comparison.
- **Bonus - comparison with other techniques:** [report](reports/Comparison.md), [why these four studies](Comparison_Guideline.md), [source](../oran_blackbox_arbiter/experiments/), [results](../oran_blackbox_arbiter/results/extra/). It adds to the results above and changes none of them.

Run from `oran_blackbox_arbiter/` in MATLAB:

```matlab
addpath('lp','tests'); test_B
addpath('lp','qp','tests'); run_B_verification
addpath('qp','tests'); test_C
addpath('qp','tests'); run_C_verification
addpath('radio','tests'); test_D
addpath('radio','tests'); run_D_demo
```

**Current scope:** pure weighted quadratic disagreement only (no extended-QP smoothing term; hard slew-rate constraints remain). The shared pure-QP fixture has action `[0.57; 0.35; 0.595; 0.335]` and full objective `0.25135`. The [integration guide](MATH404_00_Integration.md) and [Member A guide](MATH404_A_System_Experiments.md) reflect this scope. Older design documents may describe the excluded extension; use the current Member C derivation for the active formulation. The end-to-end comparison is in [Member A's report](reports/A.md).

## First integration

By the end of day 2, run the single-cell example with MILP disabled. Check normalized and physical values before extending to three cells. This is done: run `main` from `oran_blackbox_arbiter/`.

## Source and scope

- MATH404_Project_Design.md records the three laws, decisions, proofs and post-finals limitations.
- The [English technical report (PDF, historical baseline draft)](../MATH404_Technical_Report_v2.pdf) reflects an earlier draft (including prior extended-QP wording); current module reports, the [Final Integration Verification Report](reports/Final_Integration_Verification.md), and active integration guides govern the pure-QP implementation.
- The opening example uses one cell and two slices. Values in the radio test are illustrative. Keep raw runs and identify every assumption before making performance claims.
- The core is LP plus QP with an analytical KKT check. Admission is optional. Any new interface change should be agreed with all four owners.

## Implementation guides

- [Member C implementation guide](MATH404_C_Antigravity_Implementation_Guide.md)
- [Member D implementation guide](MATH404_D_Antigravity_Instructions.md)
- [Project design and mathematical scope](MATH404_Project_Design.md)
