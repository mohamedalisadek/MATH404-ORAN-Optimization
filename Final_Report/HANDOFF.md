# Handoff note for the final report (not part of the report)

## What the team must supply

Search the source for `TEAM TO SUPPLY`. Open items:

- Names of members A, C and D, and all student IDs. Check that "Mohammed Ashraf" is the full name wanted for member B.
- Instructor name and submission date. The rubric sheet also asks for a project number.
- AI use in parts A and D (Appendix D).
- Who did the final verification, the report review and the slides (Appendix D).

## Where the report differs from the writing guide, and why

- **Section 6.5 was added.** The course rubric grades "comparison with different techniques (analytical, physical, existing algorithms, Matlab routines)". The guide had no section for this.
- **The bonus comparison is included** in Section 6.5 and Appendix E, marked as supplementary. The frozen main results are unchanged.
- **27 body pages instead of 18 to 25.** The rubric gives no page limit.
- **"Average" is the unweighted mean.** A projected weighted average is exactly the QP, as the report states.

## Result files used

`results/A/full/**`, `results/B/*`, `results/C/pure_qp_kkt_verification.json`, `results/verification/*`, `results/extra/*`, and the reports in `knowledge_base/reports/`. Appendix C maps each table and figure to its file.

## Points to know

- The verification report says 426 QP-KKT pairs for the base and light runs. The files contain 420 (240 + 180). The report uses 420.
- The base and light runs were not repeated after the precision fix. The report says so.
- The mean assigned bandwidth in Table 6.4 comes from Member A's report, because the committed summary files do not contain that column. The supplementary study measured the same value (0.902).
- `results/extra/` and the code behind it were added in the same pull request as this report, on top of commit `93e965c`.
- To redraw the figures, run `python make_figures.py ../../oran_blackbox_arbiter` inside `figures/`.

## Build

`sh build.sh`, or upload the folder to Overleaf and compile `main.tex` with pdfLaTeX. Last local build: no errors, no undefined references, no overfull lines. Every page was checked by eye.
