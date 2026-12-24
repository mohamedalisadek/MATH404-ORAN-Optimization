# MATH 404 | Integration and team handoff

**Status (December 24, 2026):** Integration and independent verification are **complete** on pure weighted LP vs. pure QP (hard slew limits retained; optional MILP disabled). See [Member A's report](reports/A.md) and the [Final Integration Verification Report](reports/Final_Integration_Verification.md) for all verified commands, precision resolution (`solve_qp`), and timings.

**First two days** — Run one case from proposals to network metrics. All four modules (`core/`, `lp/`, `qp/`, `radio/`) are integrated under the shared fixture and tested end-to-end. This guide documents the frozen v2 interface.

**Active scope:** LP (weighted absolute disagreement) and pure QP (weighted squared disagreement), with KKT as an independent implementation of the same QP. No movement/smoothing penalty, no smoothing sweep; hard slew limits remain. Optional MILP is not implemented and stays disabled.

## Ownership and dependencies

| Owner | Early handoff | Inputs | Acceptance evidence |
|---|---|---|---|
| A · System and experiments | Day 1 configuration, example and bounds for everyone | B and C solutions, C projection, D trace and KPIs | Clean run and comparison table with MILP disabled |
| B · LP | Day 2 solver and tests to A and C | A’s cfg.con | Cost 0.72, tie case, proof and sensitivity curve |
| C · QP and KKT | Day 2 projection and quadprog to A, verification on day 3 | Same inputs as B | Solver comparison and KKT residual table |
| D · Wireless | Day 1 sample observation and day 2 reference results to A | Physical action from A | Independent 10 J and 12,000 bits/J calculation and three-cell case |

## File ownership

~~~text
main.m                         A
core/                          A  default_config, build_constraints, to_physical
                                  propose_actions, inject_fault, check_action
                                  run_baseline, run_case, run_batch
lp/                            B  solve_lp, lp_cost
qp/                            C  solve_qp, solve_kkt, project_blocks
radio/                         D  make_trace, evaluate_radio
optional/milp/                 B  solve_milp, optional tests
tests/                         A  reference_case, test_A, test_integration
                               B  test_B     C  test_C     D  test_D
results/{A,B,C,D}/             Each owner stores their data and plot scripts
../knowledge_base/reports/{A,B,C,D}.md            Each owner writes their methods and evidence
~~~

A integrates using relative paths. Add optional folders only when enabled. Core execution must work without existing results or optional dependencies. With Git, each owner works on a separate branch and A merges. Otherwise exchange only the files you own and preserve their relative paths.

## First integration test · A

Save this test as `tests/test_integration.m` and run from the `oran_blackbox_arbiter/` root (verified passing in MATLAB R2026a Update 4; see [Final Integration Verification](reports/Final_Integration_Verification.md)).

~~~matlab
addpath('core','lp','qp','radio','tests')
[cfg,U,w,v,obs] = reference_case();
assert(~cfg.enableMILP)
ref = cfg.con;
cfg.con = build_constraints(v,cfg);
for name = {'lb','ub','Aineq','bineq'}
    key = name{1};
    assert(isequal(size(cfg.con.(key)),size(ref.(key))))
    assert(norm(cfg.con.(key)-ref.(key),inf)<1e-10)
end
lp = solve_lp(U,w,v,cfg);
qp = solve_qp(U,w,v,cfg);
kt = solve_kkt(U,w,v,cfg);
for item = {lp,qp,kt}
    s = item{1};
    assert(s.feasible && s.exitflag==1 && isempty(s.admission))
    assert(isequal(size(s.action),[4 1]) && all(isfinite(s.action)))
    assert(isfinite(s.runtime_ms) && s.runtime_ms>=0)
    x = s.action;
    assert(max([0;ref.lb-x;x-ref.ub;ref.Aineq*x-ref.bineq])<=1e-6)
end
assert(abs(lp.objective-.72)<1e-6)
assert(norm(lp.action-[.4;.2;.5;.3],inf)<1e-6)
assert(norm(qp.action-[.57;.35;.595;.335],inf)<1e-6)
assert(norm(qp.action-kt.action,inf)<1e-6)
assert(abs(qp.objective-.25135)<1e-6)
assert(abs(qp.objective-kt.objective)<1e-6)
[proj,info] = project_blocks([.6;.4;.65;.50],ref,cfg.tol);
assert(info.converged && norm(proj-[.6;.4;.575;.425],inf)<1e-6)
physical = to_physical(lp.action,cfg);
assert(norm(physical-[15;10;.50;.30],inf)<1e-5)
% Use exact physical values for the independent radio fixture.
k = evaluate_radio([15;10;.50;.30],obs,cfg);
assert(abs(k.energy_J-10)<1e-8 && abs(k.bitsPerJ-12000)<1e-6)
kEnd = evaluate_radio(physical,obs,cfg);
assert(abs(kEnd.bitsPerJ-12000)<.1)
disp('Core one-cell integration passed')
~~~

**Diagnose the first failure.** A checks constraints and conversion, B checks LP cost, C checks QP and KKT decisions, and D checks link metrics once physical inputs are correct. If the fixture passes but the loop differs, inspect seeds, method order and previous-action updates.

## Integration schedule

1. **Day 3** — Run ten steps with one cell, then three. Start each method from the same action and maintain separate histories of executed actions. Reordering methods should affect timing alone.
2. **Day 4** — Compare clean, spike, drift and genuine demand steps with matched external inputs. Separate single-step sensitivity from accumulated effects. Test faulty weights below, at and above 0.5. Compare pure QP against LP and projected baselines; retain the hard slew-rate limits. Time a pilot before scaling up.
3. **Day 5** — Freeze results. Keep the optional unimplemented MILP disabled for this phase. Run the core with the optional folder off the path. Each owner delivers a reproducible figure and report section.
4. **Day 6** — B and C review each other. D checks units with A. Run from a clean session and record commands, versions, errors, seeds and all failures.
5. **Day 7** — Each owner explains a result, its mathematical rationale and limits to a teammate. Check course requirements.

## Evidence for evaluation

| Level | Owners | Minimum evidence |
|---|---|---|
| Optimization | B and C with A’s measurements | Feasibility, KKT checks, solution errors, median/p95/p99 timing and failures |
| Arbitration | A, B and C | Clean versus faulty deviation, movement, response time and weight sensitivity |
| Wireless | D and A | Served data, demand satisfaction, bits/J, Jain index and resource allocation |

Use common external metrics. LP and QP native objective values use different scales. QP and KKT implement the same decision rule. At equal weights the projected average should match pure QP.

## Handoff template

~~~text
Role / version:
Files and new dependencies:
Run command from project root:
MATLAB version + toolboxes:
Tests passed / failed, expected vs actual:
Results path + report section:
Known limitations / remaining blocker:
Reviewer:
~~~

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

A converts power once before radio evaluation. Here, watts equal 5 + 25 × normalized power. Shares stay fractional. LP and pure-QP actions and the independent radio fixture have recorded standalone MATLAB verification; the complete A integration test is pending.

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
