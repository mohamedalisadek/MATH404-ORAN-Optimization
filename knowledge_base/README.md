# MATH 404 | Open RAN · Team pack v2

## Start here

1. Read the [English technical report](../MATH404_Technical_Report_v2.pdf) or the [Egyptian Arabic explanation](MATH404_Explained_AR.md).
2. Review the [integration guide](MATH404_00_Integration.md) for function names, variable order, units and the common test case.
3. Assign owners using the [four-member plan](MATH404_Four_Member_Plan.md). Each owner can begin independently with the fixture in their guide.

| Owner | Guide | First handoff |
|---|---|---|
| A | [System and experiments](MATH404_A_System_Experiments.md) | Configuration, constraints, shared fixture and experiment setup (pending) |
| B | [LP and robustness](MATH404_B_LP_Robustness.md) | LP solver, cost of 0.72 and tie test (pending) |
| C | [QP and KKT](MATH404_C_QP_KKT.md) | [Verified Pure QP and analytical KKT](reports/C.md) |
| D | [Wireless simulation](MATH404_D_Wireless.md) | [Verified wireless evaluator and trace](reports/D.md) |

## Verified standalone modules — December 23, 2026

Member C and Member D are now implemented and tested in MATLAB R2026a Update 4.

- **C — Pure QP / analytical KKT:** [source](../oran_blackbox_arbiter/qp/), [mathematical derivation and independent verification](MATH404_C_Pure_QP_Analytical_Verification.md), [implementation report](reports/C.md), [results](../oran_blackbox_arbiter/results/C/). The recorded MATLAB tests passed 8 deterministic cases, 80 random multicell cases, 15 expanded original-constraint checks, and validation/failure checks. Maximum QP–KKT action difference: `1.8647e-9`.
- **D — wireless simulation:** [source](../oran_blackbox_arbiter/radio/), [implementation report](reports/D.md), [results](../oran_blackbox_arbiter/results/D/). Seven standalone test groups passed; the fixed-action three-cell demonstration saved 120 evaluation rows. Fixed-action results are not an LP/QP comparison.

Run from `oran_blackbox_arbiter/` in MATLAB:

```matlab
addpath('qp','tests'); test_C
addpath('qp','tests'); run_C_verification
addpath('radio','tests'); test_D
addpath('radio','tests'); run_D_demo
```

**Current scope:** pure weighted quadratic disagreement only (no extended-QP smoothing term; hard slew-rate constraints remain). The shared pure-QP fixture has action `[0.57; 0.35; 0.595; 0.335]` and full objective `0.25135`. Older team guides describing rho=0.2 and corresponding fixture results are historical; the current Member C derivation and report supersede those expectations. A and B remain pending; end-to-end comparison has not yet been executed.

## First integration

By the end of day 2, run the single-cell example with MILP disabled. Check normalized and physical values before extending to three cells. The C and D modules are available now; the team still needs A and B and end-to-end integration.

## Source and scope

- MATH404_Project_Design.md records the three laws, decisions, proofs and post-finals limitations.
- [MATH404_Technical_Report_v2.tex](../MATH404_Technical_Report_v2.tex) is the standalone editable English source. Select pdfLaTeX and compile twice. No external bibliography or images are required. The companion PDF was typeset separately from the same text. Pagination and equation appearance may differ.
- The opening example uses one cell and two slices. Values in the radio test are illustrative. Keep raw runs and identify every assumption before making performance claims.
- The core is LP plus QP with an analytical KKT check. Admission is optional. Any new interface change should be agreed with all four owners.

## Implementation guides

- [Member C implementation guide](MATH404_C_Antigravity_Implementation_Guide.md)
- [Member D implementation guide](MATH404_D_Antigravity_Instructions.md)
- [Project design and mathematical scope](MATH404_Project_Design.md)
