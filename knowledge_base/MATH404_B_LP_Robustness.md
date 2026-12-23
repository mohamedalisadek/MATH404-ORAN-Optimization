# B | Linear programming and robustness

Formulate absolute disagreement as an LP. Establish the conditions for fault resistance and show where they fail. Use the fixture independently of the QP and simulator.

## Deliverables

Send `lp/solve_lp.m`, `lp/lp_cost.m` and `tests/test_B.m` to A on day 2. C reviews. Save the deviation-versus-faulty-weight plot script, source data, residuals and tie cases in `results/B/`. Write the epigraph, proof and 50% counterexample in `../knowledge_base/reports/B.md`.

## MATLAB implementation

1. Read cfg.con and obtain [d,K] from size(U_prop). Stack $z=[x;e(:)]$ with d×K errors in column order. Return the first d entries as the action.
2. Impose $x-a_k\le e_k$ and $a_k-x\le e_k$. Positive weights make each error equal its absolute deviation at the optimum.
3. Assemble the primary LP below. Add status checks and tie-breaking.

~~~matlab
[d,K] = size(U_prop);
c = cfg.con;
R = repmat(speye(d),K,1);
I = speye(d*K);
f = [zeros(d,1); kron(w,ones(d,1))];
A = [c.Aineq sparse(size(c.Aineq,1),d*K); R -I; -R -I];
b = [c.bineq; U_prop(:); -U_prop(:)];
lo = [c.lb; zeros(d*K,1)];
hi = [c.ub; inf(d*K,1)];
[z,J,flag] = linprog(f,A,b,[],[],lo,hi,optimoptions('linprog','Display','none'));
% Check flag and nonempty z before indexing.
~~~

4. Recompute `sum(abs(x-U_prop),1)*w` and compare with the solver value. Check cell constraints, preserve the original flag and include tie-breaking in runtime.
5. For multiple optima, retain $f^Tz\le J^*+\epsilon$. Introduce nonnegative $h\ge\pm(x-v)$ and minimize their sum to select the least movement. Resolve remaining ties in fixed coordinate order while preserving earlier optima within tolerance. Document when the second stage runs. Distinct actions can have the same optimal cost.

## Acceptance tests

- [ ] Verify $x=(.4,.2,.5,.3)$ and $0.4(1)+0.35(0.2)+0.25(1)=0.72$, allowing secondary-solve tolerance.
- [ ] Set every share proposal to (0.65,0.50). The final sum must be at most one. Minimum absolute share loss is 0.15 and several actions may attain it.
- [ ] For equally weighted scalar requests 0.2 and 0.8, all intermediate points are optimal. With previous action 0.55 the movement tie-break should return 0.55.
- [ ] Fix two columns at one feasible reference. Move the third along one coordinate to another feasible point. Sweep its weight through 0.1, 0.3, 0.49, 0.50, 0.51 and 0.7. Split the remainder equally. Plot deviation and repeat with slight disagreement between healthy proposals.
- [ ] Reject missing data and NaNs explicitly. Return a clear failure for infeasible constraints.

## Single-step guarantee

Let $H$ denote healthy xApps, $\alpha$ the remaining weight, $x_0$ a feasible reference and $D=\|x^*-x_0\|_1$. By the triangle inequality each healthy loss increases by at least $D-2\|a_k-x_0\|_1$. Each other loss can decrease by at most D. Weight and sum these changes. Optimality relative to the reference gives

$$
(1-2\alpha)D\le2\sum_{k\in H}w_k\|a_k-x_0\|_1.
$$

If $\alpha<0.5$ and healthy proposals coincide at the reference, D is zero. Add the objective tolerance to the right side for an approximate feasible solution. Evaluate closed-loop behavior separately. This LP bound provides no MILP or service guarantee.

## Optional admission module

After the core passes, isolate `solve_milp.m` and its tests in `optional/milp/`. Use intlinprog with binary admission per xApp and exclusion cost $c_k=\tau d w_k$. Relax both signed error bounds with $e_{kj}+M_{kj}(1-y_k)$ where $M_{kj}$ is the larger distance from the proposal to either coordinate bound. Enforce minimum admission and any pairwise exclusions. Check graph compatibility with the required count. Restore the constant $\sum c_k$ in the returned cost.

For the fixture use $\tau=0.2$, at least two admissions and no graph. Admitting all costs 0.72. Excluding the first, second or third costs 0.62, 0.78 or 0.62 respectively. Show both 20 W and 40 W solutions before tie-breaking. If the team cannot reproduce and explain both by day 5, submit LP alone. Keep the LP independent of all optional files.

## Shared MATLAB interface · v1

All five guides use the same interface and test case. Wrap existing functions to preserve working code. Coordinate changes to data formats through A and both owners of the affected interface.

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
- `sol` contains `action, objective, runtime_ms, feasible, exitflag, admission, info`. Include constants in the objective and model assembly and tie-breaking in elapsed milliseconds. Use a logical feasibility flag. Set `exitflag` to 1 for verified success, 0 for early termination before verification and a negative value for failure. Preserve `info.rawExitflag` when available. Continuous methods return `admission=[]`. When no valid solution exists, return `nan(d,1)`, a NaN objective and an explanation in `info.message`. A handles fallback.
- `obs.demand_bps` is a nonnegative q×1 vector. `obs.gain` contains q×M linear power gains from transmitting cells (columns) to receivers (rows). Receiver i belongs to cell `ceil(i/N)`. Keep observations and fault labels outside solver inputs.
- `kpi` returns q×1 vectors `sinrLin, capacity_bps, served_bps`, an M×1 vector `allocatedShare` and scalars `energy_J, bitsPerJ, demandSatisfaction, jain`. Return NaN for undefined ratios and count these cases.

## Independent reference case

Use this fixture until A supplies `tests/reference_case.m` with signature `[cfg,U_prop,w,u_prev,obs] = reference_case()`. Radio parameters are illustrative.

~~~matlab
cfg = struct('M',1,'N',2,'K',3,'T',1,'dt_s',0.1, ...
    'Pmin_W',5,'Pmax_W',30,'Ptot_W',40,'sMin',[.15;.20], ...
    'dp_W',12,'ds',.35,'rho',.2,'tol',1e-8,'enableMILP',false);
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

A converts power once before radio evaluation. Here, watts equal 5 + 25 × normalized power. Shares stay fractional. These are calculated expectations pending MATLAB verification.

| Method | Normalized action | Watts followed by shares |
|---|---|---|
| Priority | [1, .2, .8, .2] | [30, 10, .8, .2] |
| Average | [8/15, .4, 17/30, 11/30] | [55/3, 15, 17/30, 11/30] |
| LP | [.4, .2, .5, .3] | [15, 10, .5, .3] |
| QP and KKT at rho=0 | [.57, .35, .595, .335] | [19.25, 13.75, .595, .335] |
| QP and KKT at rho=.2 | [.575, 43/120, .5875, 17/48] | [19.375, 335/24, .5875, 17/48] |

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

Explain each mathematical step independently, keep optional modules removable and support claims with proof, saved experiments or appropriate references. Agree on any filename or tolerance changes as a team. Use `MATH404_Project_Design.md` for the formulation.
