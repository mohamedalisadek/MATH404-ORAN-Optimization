# MATH 404 | Four parallel workstreams
**Open RAN conflict arbitration · Proposed team plan · 22 December 2026**

Keep the project laws and mathematics in MATH404_Project_Design.md. Four people cover the five original responsibilities. Assign by existing work and availability. The person with the most time takes A. Each owner writes their own tests, figure, report section and discussion notes.

| Owner | Scope | Start immediately with | First deliverable |
|---|---|---|---|
| A · Two roles | Original 1 + 5. System integration and experiment automation | Reference inputs, stored expected outputs and a stub evaluator | Two separate entry points for one case and a batch of cases |
| B | Original 2. LP and robustness, optional MILP | Normalized fixture and bounds below | linprog result, cost and tie test |
| C | Original 3. QP, KKT and projection checks | Same fixture plus binding-budget case | quadprog results at two smoothing settings |
| D | Original 4. Wireless simulation | Physical action table and a seeded channel | One-cell evaluation and hand calculation |

**Why combine A’s roles?** The person running one scenario also knows how to repeat it, save results and run comparisons. Keep LP and QP with separate people so the two main mathematical tasks proceed in parallel. D owns network observations and channel traces. A owns xApp proposals, fault schedules and experiment seeds. No one waits for a full simulation to start testing.

## First 30 minutes

- [ ] Assign A–D. Mark each existing file as reuse, adapt or missing and name its owner. Keep the current working output.
- [ ] Agree on the interface and test data below. Each person can copy the constants into a local test immediately. A consolidates them into a shared test later that day.
- [ ] Pick a common MATLAB version and timing machine. Set a 15-minute integration check at the end of Day 2. Avoid changing shared fields without updating all four tests.

## Shared contract · agree before coding

Use the existing names if they already work. The suggested MATLAB interface is

~~~matlab
cfg.enableMILP = false;
sol = solve_xxx(U_prop, w, u_prev, cfg);
% U_prop is d x K, one normalized xApp proposal per column.
% w is K x 1, positive and sums to 1. u_prev is d x 1, normalized.
% sol.action is d x 1, normalized. Runtime is in milliseconds.
% Other fields: objective, runtime_ms, feasible, exitflag, admission.
% Use an empty admission field for continuous methods.
~~~

Stack all powers in cell-major order followed by all fractional shares in the same order. Use d = 2MN. Convert W to normalized power with (p − 5)/25 in the reference case. Convert back once at the radio boundary. Keep solver inputs free of channel gains, traffic and injected fault labels. All controllers share their initial action and external traces. Each has its own executed history during closed-loop tests.

## Independent starter inputs

~~~matlab
% Each column is one app, ordered throughput, energy, fairness.
U_prop = [1 .2 .4; .2 .2 .8; .8 .5 .4; .2 .3 .6];
w = [.40; .35; .25];
u_prev = [.60; .40; .55; .45];
lb = [.12; 0; .20; .20];
ub = [1; .88; .90; .80];
Aineq = [1 1 0 0; 0 0 1 1];
bineq = [1.2; 1];
~~~

B and C can pass these arrays directly into their unit tests before A finishes the shared builder. D uses the physical table below without calling any solver. A can use the expected outputs as mock records, tagged mock=true and excluded from every reported run.

## Shared numerical tests

One cell, two slices, powers 5–30 W, total 40 W, share floors 15% and 20%, maximum moves 12 W and 35 percentage points. The inputs below are physical values before normalization.

| Input | Power 1 (W) | Power 2 (W) | Share 1 | Share 2 | Weight |
|---|---:|---:|---:|---:|---:|
| Throughput | 30 | 10 | 0.80 | 0.20 | 0.40 |
| Energy | 10 | 10 | 0.50 | 0.30 | 0.35 |
| Fairness | 15 | 25 | 0.40 | 0.60 | 0.25 |
| Prior action | 20 | 15 | 0.55 | 0.45 | — |

| Analytical check | Power 1 (W) | Power 2 (W) | Share 1 | Share 2 |
|---|---:|---:|---:|---:|
| Projected priority | 30 | 10 | 0.80 | 0.20 |
| Projected unweighted mean | 18.33333 | 15 | 0.566667 | 0.366667 |
| LP | 15 | 10 | 0.50 | 0.30 |
| QP, rho = 0 | 19.25 | 13.75 | 0.595 | 0.335 |
| QP, rho = 0.2 | 19.375 | 13.95833 | 0.5875 | 0.354167 |

Use full precision in tests. The table is rounded. The separate share projection (0.65, 0.50) must give (0.575, 0.425) when the budget is one and individual bounds permit. These are expected values, pending execution.

## Responsibilities and completion checks

### A · Two jobs in parallel

**A1 — System and integration.** Own configuration, unit conversion, shared bounds, three xApp generators, method registration and the single-run driver. Use the static inputs while D builds observations. Export proposals and clean copies before injecting faults. Prove recursive feasibility for fixed budgets. Check one and three cells.

**A2 — Baselines and experiments.** Build a batch runner, paired seeds, fault injection, result schema and cross-method summary. Use stored fixture outputs while B and C build solvers. Implement projected priority and projected unweighted averaging by calling a shared projection routine when available. For early tests the reference baseline actions are already feasible. Verify equal-weight zero-smoothing QP matches projected averaging. Keep failures visible.

**Done** when a fresh session produces a table and comparison figure from real runs with MILP absent. Write architecture and experiment protocol. Each specialist supplies their own technical plots and interpretation. D reviews the unit boundary.

### B · LP and robustness

- [ ] Derive the epigraph constraints, implement linprog and independently recompute absolute loss. Verify the fixture gives 0.72.
- [ ] Check a binding budget and an equal-weight tie. Document the movement tie-break, remaining tie rule and runtime overhead.
- [ ] Prove the conditional robustness bound. Generate a simple three-app fault sweep locally before connecting to A. Cover faulty weight below, at and above 0.5 and include disagreement among reliable apps.
- [ ] Deliver the LP section and plot of clean-to-fault deviation against faulty weight. C reviews the derivation.

**Optional admission** starts only after the LP passes. Use a separate module with box-tight Big-M, fees, feasible graph and admission counts, and explicit tie handling. With tau = 0.2, at least two admissions and no graph, costs for accepting all or rejecting apps 1, 2 and 3 are 0.72, 0.62, 0.78 and 0.62. Verify the two winners use 20 W and 40 W. Drop admission if the team cannot reproduce and explain it before results freeze.

### C · QP and analytical verification

- [ ] Derive the Hessian and complete the square. Implement quadprog and the independent KKT projection solver. Expose a projection function for A's baselines.
- [ ] Check inactive budgets, binding floors and caps, and flat multiplier intervals. Record action differences and the four KKT residuals. Compare action vectors even when different multipliers work.
- [ ] Test a temporary spike and a genuine step locally. Show the trade-off between movement and response delay for different smoothing settings.
- [ ] Deliver the derivation, residual table and smoothing plot. B reviews the equations. KKT and quadprog solve the same model.

### D · Independent radio evaluator

- [ ] Define a minimal observation structure with A. Give it a static sample on Day 1. Run the reference physical actions directly over identical seeded traces.
- [ ] Document bandwidth, noise, PRB overlap, interference, power distribution and base-station power model. Keep unassigned resources idle in the course scenario.
- [ ] Check one link by hand, then three cells. Cap delivered traffic by demand and define zero-demand behavior. Check interference monotonicity with all other inputs fixed.
- [ ] Deliver the wireless section and a figure comparing service, bits/J and allocation. A checks units and reproducibility.

## Seven-day schedule

| Day | A1 + A2 | B | C | D |
|---|---|---|---|---|
| 1 | Single-case builder + mock batch | Epigraph and LP fixture | QP fixture and derivation | Channel and one-link check |
| 2 | Connect real outputs + baseline tests | Tie and budget tests | Projection API and KKT | Evaluate fixture actions |
| 3 | One-cell loop + paired pilot | Robustness proof and sweep | KKT checks and smoothing | Three-cell model |
| 4 | Multi-cell integration + timing pilot | Decide on MILP | Cross-review LP | Review integration and units |
| 5 | Freeze runs and comparison tables | Fault results and section | Residuals and section | Radio results and section |
| 6 | Assemble and rerun | Review QP | Review LP | Verify figures and references |
| 7 | All four rehearse, defend one result outside their own work and package the submission | Rehearse | Rehearse | Rehearse |

**End of Day 2** — Compare all fixture outputs. One missing method should skip only its own rows. Never present a mock as a solver result. **End of Day 3** — Save one reproducible core run before scaling. Keep MILP disabled by default. If time is short, preserve paired tests and reduce sweep size first.

## Evaluation ownership

1. **Optimization · B and C.** Solver feasibility, optimality, KKT residuals and runtime distributions. A runs comparable timings on one machine.
2. **Arbitration · A, B and C.** A pairs clean and faulty inputs. B measures robustness. C measures total variation and response to a real change.
3. **Wireless · D.** Compare delivered throughput, served demand, energy efficiency, fairness and allocated shares on matched external traces. A checks seeds and aggregates results.

Pilot first. Candidate settings from the design are 1 and 3 cells, 2 slices, 3/5/10/15 apps, 100 ms intervals, 1,000 steps and 30 paired seeds. Estimate runtime before scaling. Vary one factor at a time. Keep matched seeds and the core comparisons if time is tight.

## Check before submission

- [ ] Each member can justify their mathematics without AI and demonstrate one failure case.
- [ ] A fresh run completes with the optional solver removed.
- [ ] Each research claim points to a proof, a saved experiment or an appropriate reference. Mark remaining hypotheses clearly.
- [ ] Verify course requirements when the extracted material arrives. Leave partial requests, alternative normalization, sleep states and power–bandwidth coupling for the research phase.
