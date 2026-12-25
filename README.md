# MATH 404 | Open RAN Optimization

Resource allocation and conflict arbitration for Open RAN using LP and pure QP.

## Project documentation

All Markdown project documentation, member guides, mathematical derivations, and implementation reports are organized in the [Knowledge Base](knowledge_base/README.md).

- [Technical report (PDF, historical baseline draft)](MATH404_Technical_Report_v2.pdf)
- [Final Integration Verification Report](knowledge_base/reports/Final_Integration_Verification.md)
- [Member A - System integration and experiments](knowledge_base/reports/A.md)
- [Member B - LP and robustness](knowledge_base/reports/B.md)
- [Member C — Pure QP and analytical KKT](knowledge_base/reports/C.md)
- [Member D — Wireless modelling](knowledge_base/reports/D.md)
- [Bonus - Comparison with other techniques](knowledge_base/reports/Comparison.md)
- [Final report (PDF)](Final_Report/MATH404_Final_Report.pdf), with its [LaTeX source and open items](Final_Report/HANDOFF.md)
- [MATLAB sources and verified results](oran_blackbox_arbiter/)

All four members' parts are implemented, integrated, and independently verified in MATLAB R2026a Update 4 (see the [Final Integration Verification Report](knowledge_base/reports/Final_Integration_Verification.md), including the dense-Hessian `solve_qp` precision fix and isolated `loop_ms` timings; full experiment details are in Member A's report).
