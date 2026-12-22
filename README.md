# MATH 404 | Open RAN · Team pack v2

## Start here

1. Read the [English technical report](MATH404_Technical_Report_v2.pdf) or the [Egyptian Arabic explanation](MATH404_Explained_AR.md).
2. Review the [integration guide](MATH404_00_Integration.md) for function names, variable order, units and the common test case.
3. Assign owners using the [four-member plan](MATH404_Four_Member_Plan.md). Each owner can begin independently with the fixture in their guide.

| Owner | Guide | First handoff |
|---|---|---|
| A | [System and experiments](MATH404_A_System_Experiments.md) | Configuration, constraints, shared fixture and experiment setup |
| B | [LP and robustness](MATH404_B_LP_Robustness.md) | LP solver, cost of 0.72 and tie test |
| C | [QP and KKT](MATH404_C_QP_KKT.md) | quadprog and projection, followed by KKT verification |
| D | [Wireless simulation](MATH404_D_Wireless.md) | Network inputs and independent 10 J and 12,000 bits/J check |

## First integration

By the end of day 2, run the single-cell example with MILP disabled. Check normalized and physical values before extending to three cells. This pack contains implementation guides and calculated expectations. The team still needs to implement and verify the MATLAB project.

## Source and scope

- MATH404_Project_Design.md records the three laws, decisions, proofs and post-finals limitations.
- MATH404_Technical_Report_v2.tex is the standalone editable English source. Select pdfLaTeX and compile twice. No external bibliography or images are required. The companion PDF was typeset separately from the same text. Pagination and equation appearance may differ.
- The opening example uses one cell and two slices. Values in the radio test are illustrative. Keep raw runs and identify every assumption before making performance claims.
- The core is LP plus QP with an analytical KKT check. Admission is optional. Any new interface change should be agreed with all four owners.
