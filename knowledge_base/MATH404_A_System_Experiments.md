# A | System integration and experiments

Make the experiment reproducible with one command. Integrate the implemented B (LP), C (pure QP and KKT) and D (wireless) modules. Keep their standalone implementations intact.

**Active scope:** no extended-QP movement penalty or smoothing experiment. Retain hard slew limits, report movement as a metric, and keep optional MILP disabled.

## Deliverables

| Files | Responsibility |
|---|---|
| `main.m` | Resolve paths relative to the entry point and select a single case or batch. |
| `core/default_config.m` and `tests/reference_case.m` | Shared settings, test inputs and enabled methods. |
| `core/build_constraints.m` and `core/to_physical.m` | Per-step bounds and one physical conversion. |
| `core/propose_actions.m` and `core/inject_fault.m` | Clean proposals and modified copies. |
| `core/run_case.m` and `core/run_batch.m` | Step execution and reproducible batches. |
| `core/run_baseline.m` and `core/check_action.m` | Baselines and independent validation. |
| `tests/test_A.m` and `tests/test_integration.m` | Unit and integration tests. |
| `results/A/` and `../knowledge_base/reports/A.md` | Comparison table, runtime plot, configuration, architecture and protocol. |

## Track 1 · Single-case runner

1. Inventory existing functions and adapt their interfaces. Start with the fixture and extend to three cells. Verify that minima fit the budgets and the initial action is feasible.
2. Build bounds around the previous executed action. Normalize the power step by `dp_W/(Pmax_W-Pmin_W)`. Repeat sMin for each cell. Set power row caps to `(Ptot_W-N*Pmin_W)/(Pmax_W-Pmin_W)` and share caps to 1.
3. Start with fixed proposals. Reuse existing policies if applicable. Otherwise document a simulated rule for each xApp. For instance, increase proposals with load and use a smaller response for energy saving. State coefficients, step size, repeated roles and weights for larger K. Verify that the demand step actually changes proposals.
4. Priority takes the first highest-weight column. Average uses the unweighted mean. Project both with C’s `project_blocks`. Use C's implemented projection and verify the shared fixture before full-loop tests. Evaluate all methods with identical external metrics.
5. Reject nonfinite actions and compute the maximum of zero, lb−x, x−ub and Aineq*x−bineq across all entries. Accept verified solutions only after independent feasibility checks. B may return a feasible action with flag 0 when tie-breaking stops; check it independently and log the incomplete tie status. On failure record the original solver status and fall back to the previous action if feasible. Otherwise stop the case and record why.
6. Send the executed action to D and log KPIs. Keep separate histories for each method and clean/fault run. Hold history fixed for single-step sensitivity.

~~~matlab
% Inside one method's loop, after choosing the method handle:
obs = trace(t);
cfg.con = build_constraints(u_prev,cfg);
U_clean = propose_actions(obs,u_prev,cfg);
U_prop = U_clean; % replace only in the fault run
sol = solver(U_prop,w,u_prev,cfg);
% Validate, choose executed normalized x and log fallback before proceeding.
u_phys = to_physical(x,cfg);
kpi = evaluate_radio(u_phys,obs,cfg);
u_prev = x;
~~~

## Track 2 · Experiments and comparison

- Test logging with `mock=true` and block report export if any mock records remain.
- Save inputs, traces and actions in MAT files. Keep method outputs separate. Write one CSV row per method and time step with `run_id, seed, scenario, method, t, faultyWeight, exitflag, fallback, runtime_ms, maxViolation, Jabs, Jsq, movement, served_bps_total, energy_J, allocatedMean`. Compute weighted absolute and squared disagreements over all supplied proposals, using the executed action. Record movement separately; it is not a QP penalty.
- Match traces and seeds across clean runs, one-step spikes, persistent drift and real demand changes. Modify a copy only. Log the affected xApp, time and value outside the solver.
- Compare LP against pure QP and projected priority/average baselines. Treat quadprog and KKT as two implementations of one decision rule. Divide total absolute clean/fault action differences by T×d for mean deviation. Divide total absolute movement between steps by (T−1)×d for TV. Return NaN for TV at T=1.
- Warm up each solver first (including an untimed solve_lp call to load Optimization Toolbox). Measure on one machine and report median, p95, p99 and the fraction exceeding the declared time budget. Separate solver and full-loop times. Group KKT and quadprog as implementations of one objective.
- Time a pilot before scaling to 1,000 steps and 30 seeds. Increase gradually across 1 and 3 cells and 3, 5, 10 and 15 xApps. Record actual counts and failures.

## Acceptance checklist (Completed & Verified)

- [x] Day 1 — `reference_case` and `default_config` aligned with D's observation and C's `project_blocks` signature.
- [x] Day 2 — Integrated B, C, and D (`test_integration` passes round trips, second-cell indexing, and binding budgets).
- [x] Day 3 — Core runs cleanly without MILP; forced failure, fallback logging, and method-order invariance verified (`test_A`).
- [x] Day 5 — Full experiment protocol (`main`), unit audits, and independent closeout verification completed; see [Member A's report](reports/A.md) and the [Final Integration Verification Report](reports/Final_Integration_Verification.md).

## Shared MATLAB interface · v2

Use this v2 interface and reference case for the active pure-QP project; it supersedes older extended-QP examples. Wrap existing functions to preserve working code. Coordinate changes to data formats through A and both owners of the affected interface.

| From → to | Call | Purpose |
|---|---|---|
| D → A | `trace = make_trace(cfg,seed)` | Return T structures. Select `obs = trace(t)`. |
| A → A | `U_prop = propose_actions(obs,u_prev,cfg)` | Generate clean normalized proposals. Inject faults into a separate copy. |
| A → B and C | `cfg.con = build_constraints(u_prev,cfg)` | Rebuild bounds for each method at every step. |
| B → A | `sol = solve_lp(U_prop,w,u_prev,cfg)` | Optional `solve_milp` takes the same arguments. |
| C → A | `sol = solve_qp(U_prop,w,u_prev,cfg)` | `solve_kkt` solves the same problem with identical inputs. |
| C → A | `[x,info] = project_blocks(b,con,tol)` | Project one vector for the baselines and KKT solver. |
| A → D | `kpi = evaluate_radio(u_phys,obs,cfg)` | Evaluate the executed action in watts and fractions. |

### Data layout

For M cells, N slices per cell and K xApps, set q = M×N and d = 2q. Each action is a column of q powers followed by q shares. Order each half by cell, then slice. Power index `i=(m-1)*N+n` pairs with share index `i+q`. Use `reshape(x(1:q),N,M).'` for an M×N power matrix. With three cells and two slices, cell 2, slice 1 uses indices 3 and 9.

- `U_prop` is d×K with one proposal per column. `w` is a positive K×1 vector summing to one. `u_prev` and `sol.action` are normalized d×1 vectors. Proposals may exceed aggregate budgets. Reject invalid dimensions, nonfinite entries and normalized inputs outside [0,1] with explicit errors.
- `cfg.con` holds d×1 vectors `lb,ub`, a 2M×d matrix `Aineq` and a 2M×1 vector `bineq`. The first M rows constrain power and the next M constrain shares. Each row selects its group with ones and has zeros elsewhere. Enforce `Aineq*x <= bineq`.
- `sol` contains `action, objective, runtime_ms, feasible, exitflag, admission, info`. Include constants in the objective and model assembly and tie-breaking in elapsed milliseconds. Use a logical feasibility flag. Use `exitflag=1` for verified success, a negative value for failure, and `exitflag=0` for incomplete termination. For B, a feasible action with flag 0 means an optimal-cost action was obtained but tie-breaking did not finish; accept only after independent feasibility validation and log the incomplete tie status separately. An infeasible or invalid action must never be executed. Preserve `info.rawExitflag` when available. Continuous methods return `admission=[]`. When no valid solution exists, return `nan(d,1)`, a NaN objective and an explanation in `info.message`. A handles fallback.
- `obs.demand_bps` is a nonnegative q×1 vector. `obs.gain` contains q×M linear power gains from transmitting cells (columns) to receivers (rows). Receiver i belongs to cell `ceil(i/N)`. Keep observations and fault labels outside solver inputs.
- `kpi` returns q×1 vectors `sinrLin, capacity_bps, served_bps`, an M×1 vector `allocatedShare` and scalars `energy_J, bitsPerJ, demandSatisfaction, jain`. Return NaN for undefined ratios and count these cases.

## Independent reference case

Use this fixture until A supplies `tests/reference_case.m` with signature `[cfg,U_prop,w,u_prev,obs] = reference_case()`. Radio parameters are illustrative.

~~~matlab
cfg = struct('M',1,'N',2,'K',3,'T',1,'dt_s',0.1, ...
    'Pmin_W',5,'Pmax_W',30,'Ptot_W',40,'sMin',[.15;.20], ...
    'dp_W',12,'ds',.35,'tol',1e-8,'enableMILP',false);
cfg.radio = struct('B_Hz',1e6,'N0_W_Hz',1e-15,'P0_W',50,'slope',2);
U_prop = [1 .2 .4; .2 .2 .8; .8 .5 .4; .2 .3 .6];
w = [.40;.35;.25];
u_prev = [.60;.40;.55;.45];
cfg.con.lb = [.12;0;.20;.20];
cfg.con.ub = [1;.88;.90;.80];
cfg.con.Aineq = [1 1 0 0;0 0 1 1];
cfg.con.bineq = [1.2;1];
obs = struct('demand_bps',[1e6;2e5],'gain',[1e-10;3e-11]);
~~~

A converts power once before radio evaluation. Here, watts equal 5 + 25 × normalized power. Shares stay fractional. All unit suites (`test_A`–`test_D`) and `test_integration` are verified passing in MATLAB R2026a Update 4 (see [Final Integration Verification](reports/Final_Integration_Verification.md)).

| Method | Normalized action | Watts followed by shares |
|---|---|---|
| Priority | [1, .2, .8, .2] | [30, 10, .8, .2] |
| Average | [8/15, .4, 17/30, 11/30] | [55/3, 15, 17/30, 11/30] |
| LP | [.4, .2, .5, .3] | [15, 10, .5, .3] |
| Pure QP and KKT | [.57, .35, .595, .335] | [19.25, 13.75, .595, .335] |

## Running tests from the project root

Each `test_X` is a zero-argument function with assertions. Use a local fixture during development and switch to the shared function at integration. Run your own test first, then run the full sequence in a fresh MATLAB session with Optimization Toolbox.

~~~matlab
addpath('core','lp','qp','radio','tests')
test_A
test_B
test_C
test_D
test_integration
~~~

## Handoff

Provide MATLAB sources, a one-command test with actual results, plot data and plotting code, and a report section covering assumptions, equations, findings and limitations. Use relative paths and avoid base workspace dependencies or reseeding inside solvers. Write to `results/<role>/` and `../knowledge_base/reports/<role>.md`. Record MATLAB and toolbox versions, disclose failing tests and separate mock data from measurements.

Explain each mathematical step independently, keep optional modules removable and support claims with proof, saved experiments or appropriate references. Agree on any filename or tolerance changes as a team. Use [Member C pure-QP analytical verification](MATH404_C_Pure_QP_Analytical_Verification.md) and [Member B LP report](reports/B.md) for the active formulations; the original project design is historical where it describes the excluded smoothing extension.
