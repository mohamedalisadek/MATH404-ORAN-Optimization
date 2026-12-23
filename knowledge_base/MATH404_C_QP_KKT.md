# C | Quadratic programming and KKT

Solve one QP independently by two methods and explain why the decisions agree. Provide A with projection for the baselines. Start with the fixture before the driver is ready.

## Deliverables

- Day 2 — Send A `qp/solve_qp.m`, `qp/project_blocks.m` and the signature of `qp/solve_kkt.m`. If projection is unfinished, send the interface and fixture so A can use known outputs.
- Day 3 — Deliver `tests/test_C.m` and a comparison table. On day 5 submit residuals, step-response data and plots in `results/C/` and derivations and results in `../knowledge_base/reports/C.md`. B reviews.
- Use quadprog in solve_qp. Use only analytical projection in solve_kkt. Keep project_blocks independent of quadprog.

## 1. Quadratic formulation

$$
J(x)=\sum_k w_k\|x-a_k\|_2^2+\rho\|x-v\|_2^2,\qquad \rho\ge0.
$$

The first term measures disagreement. The second penalizes movement even within permitted limits. Start at rho=0 to isolate the loss choice. Derive the gradient by hand. Since weights sum to one, $H=2(1+\rho)I$ is positive definite and the optimum is unique whenever feasible.

~~~matlab
c = cfg.con;
d = size(U_prop,1);
g = U_prop*w + cfg.rho*u_prev;
H = 2*(1+cfg.rho)*speye(d);
f = -2*g;
[x,fval,flag] = quadprog(H,f,c.Aineq,c.bineq,[],[],c.lb,c.ub,[], ...
    optimoptions('quadprog','Display','none'));
% Only after checking success:
J = sum((x-U_prop).^2,1)*w + cfg.rho*sum((x-u_prev).^2);
b = g/(1+cfg.rho);
~~~

Return J in sol.objective. The solver’s fval omits $\sum_k w_k\|a_k\|^2+\rho\|v\|^2$. Restore this constant before comparing objectives.

## 2. Projection and KKT derivation

Complete the square to minimize $\frac12\|x-b\|^2$ over the same constraints. Each row of con.Aineq selects a disjoint block by its unit entries. Read the corresponding cap from con.bineq. Check that each coordinate belongs to exactly one row.

1. Verify $l\le r$ and $\sum l_i\le B$ for each block. Report infeasibility explicitly.
2. Compute $x_i=\min(r_i,\max(l_i,b_i-\lambda))$ at $\lambda=0$. Accept if the sum fits the cap.
3. Otherwise bisect from lo=0 to hi=max(b−l) within the block. The sum is nonincreasing. Raise lo when the midpoint sum exceeds B and lower hi otherwise. Use hi for feasibility. Stop at width ≤tol or 80 iterations. Report nonconvergence if the tolerance is unmet.
4. Restore coordinate order. Return per-row lambda, iterations and converged in info. Derive the transformed multipliers $\mu=(l-b+\lambda)_+$ and $\nu=(b-\lambda-r)_+$.

| Block test | Residual |
|---|---|
| Primal | Maximum of zero and all entries of $l-x,x-r,\sum x-B$ |
| Dual | Largest violation of multiplier nonnegativity |
| Stationarity | $\|x-b-\mu+\nu+\lambda\mathbf1\|_\infty$ |
| Complementarity | Largest absolute value among $\mu_i(l_i-x_i),\nu_i(x_i-r_i),\lambda(\sum_i x_i-B)$ |

Scale multipliers by $2(1+\rho)$ for comparison with the original objective. Several shifts may yield the same decision when all coordinates hit bounds.

## 3. Acceptance tests

- [ ] Verify the shared actions and full objectives of 0.25135 at rho=0 and 0.2544583333333333 at rho=0.2. Compare decisions and costs. Start with coordinate tolerance $10^{-6}$, investigate discrepancies against quadprog settings and log actual residuals.
- [ ] With unit cap and [0,1] bounds, project (0.65,0.50) to (0.575,0.425). Raising the first minimum to 0.60 gives (0.60,0.40).
- [ ] For $b=(1,0.3), l=(0,0.2), r=(0.6,1), B=0.8$, every shift from 0.1 through 0.4 yields (0.6,0.2) within precision.
- [ ] Test three cells and seeded random cases. Report maximum errors per run alongside averages. Match A’s projected average at equal weights and rho=0.
- [ ] From a common start test a one-step pulse and a sustained change for rho values 0, 0.2, 1 and 2. Report movement and time to enter a declared band around the new decision. Record any failures to reach it.

Explain the difference between hard movement bounds and smoothing, and how separate power and share blocks enable projection. Reduced movement alone cannot establish network stability.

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
