# Member A: System Integration and Experiments Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One MATLAB command that runs matched LP / QP / KKT / baseline experiments end to end and saves a reproducible comparison table and figure.

**Architecture:** `core/` holds small pure functions (constraints, conversion, proposals, faults, checks). `run_case` composes them with B's and C's solvers and D's radio model for one method and one trace. `run_batch` repeats `run_case` over paired seeds and scenarios, then writes results.

**Tech Stack:** MATLAB; Optimization Toolbox (`linprog`, `quadprog`) for LP and QP only.

**Spec:** `knowledge_base/MATH404_A_System_Experiments.md`, with `MATH404_00_Integration.md` and `MATH404_Project_Design.md`. Follow the guides on main as of commit 275ebb2: pure QP, no smoothing penalty and no smoothing sweep. The design record is historical where it describes smoothing.

## Global Constraints

- All code paths below are relative to `oran_blackbox_arbiter/`, which is the MATLAB project root. The report goes to `knowledge_base/reports/A.md`.
- Edit only A's files: `main.m`, `core/`, `tests/reference_case.m`, `tests/test_A.m`, `tests/test_integration.m`, `tests/test_A*_*.m`, `results/A/`, and the report. Do not edit `lp/`, `qp/`, `radio/`.
- Action layout: `q=M*N`, `d=2q`, powers then shares, each cell-major. Solver values are normalized; convert to watts once, just before `evaluate_radio`.
- Limits: 5 to 30 W per slice, 40 W per cell, share floors 0.15 and 0.20, steps of 12 W and 0.35 share, `dt_s=0.1`, `tol=1e-8`, `enableMILP=false`.
- Pure QP only. No `rho` anywhere in Member A's code or outputs. Fixture: action `[.57;.35;.595;.335]`, cost `.25135`.
- Commits carry the repository user's name only: no `Co-Authored-By` or other attribution lines.
- Tests: each task has its own zero-argument `tests/test_A<N>_<name>.m`, runnable alone. `tests/test_A.m` calls every one that exists by name.
- Test command (`TEST <name>` below), run from the project root: `matlab -batch "addpath('core','lp','qp','radio','tests'); <name>"`. Run independent test files as separate MATLAB processes at the same time. Keep each test file under about a minute. Never run anything else during a timing measurement.
- Never pass channel, demand or fault labels to a solver. Never reseed inside a solver. No base-workspace dependencies.
- Every failure stays in the output. Mock records can never be exported.

## Blockers

| # | Blocker | Who resolves it | Blocks | Meanwhile |
|---|---|---|---|---|
| 1 | Closed: Optimization Toolbox installed; `test_B`, `test_C`, `test_D` pass on R2026a on A's PC | - | - | - |
| 2 | Closed: B's LP is on main | - | - | - |
| 3 | Closed: no smoothing sweep, as the guide says | - | - | - |
| 4 | Closed: use R2026a on A's PC for all runs and timings | - | - | - |
| 5 | Rubric and slides not yet checked | Team | Final report scope | Everything else |

## Review Focus

1. A share sum over budget by 1e-7: `evaluate_radio` throws above 1e-8, while the guide's integration test allows 1e-6. `check_action` must use `cfg.tol`, so this becomes a logged fallback and not a crash. (Task 3)
2. A solver that throws (`lp:*`, `qp:*`) mid-run: record it and fall back; do not lose the batch. (Task 4)
3. Missing toolbox: report LP and QP as unavailable; never fill the table with fallback actions. (Task 4)
4. Zero total demand gives NaN ratios: count them and exclude them from means. (Task 5)
5. An infeasible configuration (`N*Pmin_W > Ptot_W`, floors above 1, bad initial action): stop before step 1 with a named error. (Task 1)

---

### Task 1: Configuration, fixture, constraints and conversion

**Files:** Create `core/default_config.m`, `core/build_constraints.m`, `core/to_physical.m`, `tests/reference_case.m`, `tests/test_A.m`, `tests/test_A1_config.m`

**Interfaces, produces:**
- `[cfg,w,u0] = default_config(M,K,T)`: Global Constraints values, `N=2`, fixture radio values, no `rho` field, `u0` = fixture `u_prev` tiled per cell
- `[cfg,U_prop,w,u_prev,obs] = reference_case()`: the guide's fixture (no `rho` field)
- `con = build_constraints(u_prev,cfg)`, `u_phys = to_physical(x,cfg)`

Weights for K>3: xApp `k` has role `mod(k-1,3)+1` (throughput, energy, fairness). Role totals stay `.40/.35/.25`, split equally among copies.

- [ ] **Step 1: Write failing tests in `test_A1_config.m`**

```matlab
[cfg,U,w,v] = reference_case();
con = build_constraints(v,cfg);
assert(norm(con.lb-[.12;0;.20;.20],inf)<1e-10)
assert(norm(con.ub-[1;.88;.90;.80],inf)<1e-10)
assert(isequal(con.Aineq,[1 1 0 0;0 0 1 1]) && norm(con.bineq-[1.2;1],inf)<1e-10)
assert(norm(to_physical([.4;.2;.5;.3],cfg)-[15;10;.5;.3],inf)<1e-10)
[c3,w3,u3] = default_config(3,5,10);
x = u3; x(3) = .9; x(9) = .25;                 % cell 2, slice 1
p = to_physical(x,c3);
assert(abs(p(3)-27.5)<1e-10 && p(9)==.25)
con3 = build_constraints(u3,c3);
assert(isequal(size(con3.Aineq),[6 12]) && isequal(find(con3.Aineq(2,:)),[3 4]))
assert(isequal(find(con3.Aineq(5,:)),[9 10]) && abs(sum(w3)-1)<1e-12)
```

Also assert that `Ptot_W=9` raises `core:InfeasibleConfig`, share floors `[.6;.6]` raise the same, and `u_prev=[1;1;.5;.5]` raises `core:InfeasibleAction`.

- [ ] **Step 2:** Run `TEST test_A1_config`. Expected: fails, `reference_case` undefined.
- [ ] **Step 3:** Implement the four functions. Bounds are `lb=max(L,v-D)`, `ub=min(1,v+D)`, with `D=[dp_W/(Pmax_W-Pmin_W); ds]` expanded per slice.
- [ ] **Step 4:** Rerun, then run `TEST test_A`. Expected: both pass.
- [ ] **Step 5:** Commit `Add Member A config, fixture and constraints`.

### Task 2: xApp proposals and fault injection

**Files:** Create `core/propose_actions.m`, `core/inject_fault.m`, `tests/test_A2_proposals.m`

**Interfaces, produces:**
- `U_prop = propose_actions(obs,u_prev,cfg)`, d×K in [0,1]
- `[U_fault,rec] = inject_fault(U_clean,fault,t)`; `fault` has `kind` (`none|spike|drift`), `xapp`, `start`, `rate`; `rec` has `xapp,t,value`

Load is `L = demand./(demand+B_Hz)` per slice; `Lbar` is its mean within the cell.

| Role | Power | Share |
|---|---|---|
| Throughput | `.5+.5L` | `.4+.6L` |
| Energy | `.1+.2L` | `.2+.2L` |
| Fairness | `.3+.4Lbar` | `(.7+.3Lbar)/N` |

Copy `r` of a role (0, 1, ...) adds `.02*r`, then clips to [0,1]. Proposals use `eta=1`: `a = u_prev + eta*(target-u_prev)`. With `eta=1`, every method sees identical clean proposals; a smaller value would hide smoothing inside the xApps.

Faults hit xApp 2 (energy) by default. A spike sets its whole column to 1 at `t==start`. Drift adds `rate*(t-start+1)` from `start` on, capped at 1.

- [ ] **Step 1: Write failing tests**

```matlab
[c,~,u0] = default_config(1,3,1);
o1 = struct('demand_bps',[1e6;5e5]); o3 = struct('demand_bps',[3e6;1.5e6]);
U1 = propose_actions(o1,u0,c); U3 = propose_actions(o3,u0,c);
assert(norm(U1(:,1)-[.75;2/3;.70;.60],inf)<1e-10)
assert(norm(U3(:,1)-[.875;.80;.85;.76],inf)<1e-10)
assert(all(max(abs(U3-U1))>.03))               % every xApp reacts to demand
f = struct('kind','spike','xapp',2,'start',5,'rate',0);
assert(isequal(inject_fault(U1,f,4),U1))
Uf = inject_fault(U1,f,5);
assert(all(Uf(:,2)==1) && isequal(Uf(:,[1 3]),U1(:,[1 3])))
```

Add a drift test (`rate=.01`, `start=5`, `t=9` adds .05) and a K=15 test (size d×15, all values in [0,1]).

- [ ] **Step 2:** Run `TEST test_A2_proposals`. Expected: fails, `propose_actions` undefined.
- [ ] **Step 3:** Implement both functions.
- [ ] **Step 4:** Rerun, then run `TEST test_A`. Expected: both pass.
- [ ] **Step 5:** Commit `Add xApp proposals and fault injection`.

### Task 3: Baselines and independent validation

**Files:** Create `core/run_baseline.m`, `core/check_action.m`, `tests/test_A3_solvers.m`

**Interfaces**
- Consumes: C's `project_blocks(b,con,tol)`; `solve_kkt` in the test
- Produces: `sol = run_baseline(name,U_prop,w,u_prev,cfg)` with `name` `priority|average` and the shared `sol` fields; `[ok,maxViolation] = check_action(x,con,tol)`

- [ ] **Step 1: Write failing tests**

```matlab
[cfg,U,w,v] = reference_case(); cfg.con = build_constraints(v,cfg);
p = run_baseline('priority',U,w,v,cfg); a = run_baseline('average',U,w,v,cfg);
assert(norm(p.action-[1;.2;.8;.2],inf)<1e-6)
assert(norm(a.action-[8/15;.4;17/30;11/30],inf)<1e-6)
k = solve_kkt(U,ones(3,1)/3,v,cfg);
assert(norm(k.action-a.action,inf)<1e-6)
assert(check_action(a.action,cfg.con,cfg.tol))
assert(~check_action([.4;.2;.5+1e-7;.5],cfg.con,cfg.tol))   % radio would throw
assert(~check_action([NaN;.2;.5;.3],cfg.con,cfg.tol))
```

Also assert that tied highest weights select the first tied column.

- [ ] **Step 2:** Run `TEST test_A3_solvers`. Expected: fails, `run_baseline` undefined.
- [ ] **Step 3:** Implement. `maxViolation = max([0; lb-x; x-ub; Aineq*x-bineq])`, or `Inf` for nonfinite `x`.
- [ ] **Step 4:** Rerun, then run `TEST test_A`. Expected: both pass.
- [ ] **Step 5:** Commit `Add projected baselines and action checks`.

### Task 4: Single-case runner and integration test

**Files:** Create `core/run_case.m`, `tests/test_integration.m`, `tests/test_A4_run_case.m`

**Interfaces, produces:** `res = run_case(cfg,method,trace,w,u0,fault,opts)`
- `method`: a name (`priority|average|lp|qp|kkt`) or a function handle with the solver signature
- `opts`: `seed`, `scenario`, `run_id`, `mock` (default false), `replayPrev` (d×T; when given, bounds use these actions, for one-step sensitivity)
- `res`: `rows` (T-row table), `X` (d×T executed), `U` (d×K×T given to the solver), `log` (failure messages), `mock`, `status` (`ok|stopped|unavailable`), `loop_ms` (T×1)
- `res.tieIncomplete` (T×1 logical): B may return a feasible action with exitflag 0 when tie-breaking stops. If `check_action` passes, execute it, set this flag and log it; it is not a fallback.

`rows` columns, in order: `run_id, seed, scenario, method, t, faultyWeight, exitflag, fallback, runtime_ms, maxViolation, Jabs, Jsq, movement, served_bps_total, energy_J, allocatedMean`. `Jabs` and `Jsq` are weighted disagreements of the executed action over all proposals in `U`. `movement` is the L1 distance from the previous action.

On an exception, nonfinite action or failed check: log it, reuse the previous action if feasible, set `fallback=true`, and keep the solver's exitflag (`-99` for an exception). If the previous action is infeasible, return `status='stopped'`. If `linprog` or `quadprog` is missing, return `status='unavailable'` with no rows.

- [ ] **Step 1: Write failing tests**
  - `testTenSteps`: all five methods with M=1 and M=3, T=10; all `status=='ok'`, `max(rows.maxViolation)<=1e-8`, no fallbacks.
  - `testForcedFailure`: a handle that throws at its 3rd call; exactly one `fallback`, `exitflag==-99` there, `X(:,3)==X(:,2)`, and T rows returned.
  - `testTieIncomplete`: a handle returning a feasible action with exitflag 0; it is executed, `fallback` is false and `tieIncomplete` is true.
  - `testOvershoot`: a handle returning share sum `1+1e-7`; falls back without an error.
  - `testMethodOrder`: run methods forward then reversed with one seed; all columns equal except `runtime_ms`.
  - `testUnavailable`: temporarily remove the folder of `which('linprog')` from the path (restore with `onCleanup`); `lp` returns `unavailable` and `height(rows)==0`.
- [ ] **Step 2:** Run `TEST test_A4_run_case`. Expected: fails, `run_case` undefined.
- [ ] **Step 3:** Implement the loop in the order given in the guide's Track 1 snippet.
- [ ] **Step 4:** Create `test_integration.m` from the code in `MATH404_00_Integration.md`, with one change: if the toolbox is missing, run the KKT and radio checks, then print `INCOMPLETE: LP and QP not run`.
- [ ] **Step 5:** Run both tests. Expected: `test_A` passes. `test_integration` passes with no INCOMPLETE line.
- [ ] **Step 6:** Commit `Add single-case runner and integration test`.

### Task 5: Batch runner and summary

**Files:** Create `core/run_batch.m`, `core/summarize_runs.m`, `tests/test_A5_batch.m`

**Interfaces, produces:**
- `out = run_batch(spec)`; `spec` has `M, K, T, seeds, methods, scenarios, faultyWeight, outDir`; `out` has `rows`, `summary`, `files`
- `s = summarize_runs(clean,fault,deadline_ms)`; `clean` and `fault` are `res` structs (`fault` may be `[]`); returns `meanDeviation, peakDeviation, TV, medianMs, p95Ms, p99Ms, missedFraction, loopMedianMs, fallbackCount, nanCount, bitsPerJ, responseSteps`

| Scenario | D's trace setting | Fault |
|---|---|---|
| `clean` | `congestion` | none |
| `spike` | `congestion` | spike at `max(1,floor(T/2))` |
| `drift` | `congestion` | drift from `max(1,floor(T/2))`, `rate=2/T` |
| `demand` | `step` | none |

- `meanDeviation = sum(abs(Xf-Xc),'all')/(T*d)`. `TV = sum(abs(diff(X,1,2)),'all')/((T-1)*d)`, NaN when T=1.
- `peakDeviation = max(sum(abs(Xf-Xc),1))/d`, the worst single step.
- `bitsPerJ` = total served bits / total energy, never a mean of ratios.
- `responseSteps` = steps after the demand change until the action stays within .05 (max norm) of its mean over the last 20% of the run; NaN if never.
- `deadline_ms=100` (the control interval). Call each solver once, untimed, per problem size.
- Faulty-weight sweep: xApp 2 gets the weight; the others split the rest equally.

- [ ] **Step 1: Write failing tests**
  - `testMetrics`: T=2, d=4, `Xc=zeros(4,2)`, `Xf=[zeros(4,1) .4*ones(4,1)]`; `meanDeviation==.2`, `peakDeviation==.4`, `TV` of `Xf` `==.4`; T=1 gives NaN `TV`.
  - `testPaired`: clean and spike runs have identical `U` before the spike, and identical traces.
  - `testMockBlocked`: any `mock=true` result raises `core:MockExport` and creates no file.
  - `testZeroDemand`: `cfg.radio.baseDemand_bps=zeros(q,1)` finishes with `nanCount>0`.
  - `testRepeatable`: two batches with one spec give identical rows except `runtime_ms`.
- [ ] **Step 2:** Run `TEST test_A5_batch`. Expected: fails, `run_batch` undefined.
- [ ] **Step 3:** Implement. Write `runs.csv` and `summary.csv`, plus `runs.mat` with cfg, traces, proposals, actions, MATLAB version and toolbox list.
- [ ] **Step 4:** Rerun, then run `TEST test_A`. Expected: both pass.
- [ ] **Step 5:** Commit `Add paired batch runner and summary metrics`.

### Task 6: One-command entry point and figures

**Files:** Create `main.m`, `results/A/plot_A.m`, `tests/test_A6_main.m`

**Interfaces, produces:** `main(mode)` with `mode` `single|pilot|full`, default `single`. `plot_A(folder)` redraws figures from saved CSVs only.

| Mode | Settings |
|---|---|
| `single` | Fixture, all available methods, prints the comparison table |
| `pilot` | M 1 and 3, K=3, T=100, 3 seeds, all scenarios; prints projected time for `full` |
| `full` | Base: M 1 and 3, K=3, T=1000, 30 seeds, all scenarios. Weight sweep: M=1, K=3, spike, weights .1 .3 .49 .5 .51 .7. Scaling: M 1 and 3, K 3 5 10 15, clean, T=100, 5 seeds |

`full` varies one factor at a time. The base grid is 240,000 steps per method. At B's and C's reported medians (LP about 14 ms, QP about 3 ms) that is roughly 70 minutes of compute; use the pilot's figure to decide.

- [ ] **Step 1:** Write a failing test: `main('single')`, called from a different current folder, returns without error and writes `results/A/single/summary.csv`.
- [ ] **Step 2:** Run `TEST test_A6_main`. Expected: fails, `main` undefined.
- [ ] **Step 3:** Implement `main` with paths from `fileparts(mfilename('fullpath'))`, and `plot_A` with two figures: runtime by problem size (median, p95, p99, 100 ms line) and method comparison (mean and peak deviation, TV, `responseSteps`, served traffic, bits/J). Force a white background; D's figure came out dark under the desktop theme. Label QP and KKT as one objective.
- [ ] **Step 4:** Run `matlab -batch "main('pilot')"`. Expected: `results/A/pilot/` holds the CSVs, MAT and both PNGs.
- [ ] **Step 5:** Commit `Add one-command entry point and figures`.

### Task 7: Full run, report and handoff

**Files:** Create `results/A/full/*`, `results/A/test_log.txt`, `knowledge_base/reports/A.md`; modify the status lines in `README.md` and `knowledge_base/README.md`

- [ ] **Step 1:** In a fresh session run `test_A; test_B; test_C; test_D; test_integration` and save the output to `test_log.txt`. Expected: all pass, with no INCOMPLETE line.
- [ ] **Step 2:** Run `matlab -batch "main('pilot')"`. If projected `full` time is unacceptable, cut seeds first, then T, and record the actual counts.
- [ ] **Step 3:** Run `matlab -batch "main('full')"`. Expected: rows for all five methods; every fallback appears in the log.
- [ ] **Step 4:** Write `A.md`: architecture, protocol, proposal coefficients, equations, results with actual counts, the feasibility induction argument, failures, limitations, versions, and the handoff template from the integration guide.
- [ ] **Step 5:** Ask D to reproduce one case from the written command and audit units. Record the reviewer and result in `A.md`.
- [ ] **Step 6:** Commit `Add Member A results and report`.

## Success metrics

| Goal | Metric | Pass |
|---|---|---|
| Correct integration | Fixture error, all five methods | Action ≤ 1e-6; LP cost .72; QP cost .25135 |
| Correct units | Radio check on `[15;10;.5;.3]` | 10 J and 12,000 bits/J |
| Feasible actions | Max violation, every executed step | ≤ 1e-8 |
| QP and KKT agree | Largest action difference | ≤ 1e-6 |
| Visible failures | Forced failure test; failures missing from log | One fallback logged; 0 missing |
| Reproducible | Rerun or reordered methods, same seed | Identical except timing |
| Fair comparison | Traces and clean proposals across methods | Identical |
| Robustness measured | Deviation at all six faulty weights | Reported for every method |
| Smoothness and response measured | TV, peak and mean deviation, `responseSteps` | Reported for every method; NaN counted |
| Runtime measured | Median, p95, p99, fraction over 100 ms | Solver and full loop, one PC |
| Scale | Planned cases completed | M {1,3} × K {3,5,10,15}; actual counts stated |
| Real data only | Mock rows in exports | 0 |
| Independent check | D reproduces one case | Signed off in `A.md` |

LP beating QP, or the reverse, is a finding and not a pass condition.
