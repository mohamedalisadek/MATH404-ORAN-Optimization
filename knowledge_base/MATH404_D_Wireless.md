# D | Wireless simulation and network KPIs

Evaluate network outcomes independently of solver readiness. Start with the physical LP action below. Inputs already use watts and fractions. Leave normalization to A.

## Deliverables

- Day 1 — Send A a sample obs and `radio/make_trace.m` or a fixed-data prototype. On day 2 provide `radio/evaluate_radio.m` and the hand calculation.
- Day 3 — Supply `tests/test_D.m` and a three-cell case. On day 5 submit plot data and scripts in `results/D/` and assumptions, equations, sources and results in `../knowledge_base/reports/D.md`. A reviews.
- Preserve an existing working network model and document its assumptions. Use the simplified reference below for integration. Separate the fixture from experiments using different models.

## 1. Match network conditions across methods

Set the recorded seed once at trace generation. Order receivers by cell and slice. Store demand in bit/s and linear gains from every cell to every receiver at each step. Save the trace or its configuration. Keep evaluate_radio deterministic and free of random draws.

Start with the fixture. Then prepare light traffic, congestion and a genuine demand step. For three cells, declare fixed serving gains and smaller cross-cell gains. Document models, sources and units for fading or path loss. Convert power gains from dB via $10^{g_{\rm dB}/10}$.

## 2. Map actions to KPIs

Use one representative receiver per slice and orthogonal frequency allocations within each cell. Spread power uniformly across each slice. Pack slices contiguously in the same order from zero on a normalized [0,1] band. Leave the remainder idle. Model cross-cell interference through overlap.

- For bandwidth $B$ in Hz, set $W_i=B s_i$. Each slice starts at the sum of preceding shares in its cell and ends one share later.
- For slices in different cells compute $o_{ij}=\max(0,\min(end_i,end_j)-\max(start_i,start_j))$. Sum received interference $p_jg_{i,m(j)}o_{ij}/s_j$ over transmitters with $s_j>0$. This band-average approximation assumes continuous transmission across allocated resources during the fixture.
- Noise is $N_0W_i$ and received signal is $p_i g_{i,m(i)}$. Divide signal by interference plus noise for linear SINR. Estimate Shannon capacity as $C_i=W_i\log_2(1+\mathrm{SINR}_i)$.
- Serve $R_i=\min(C_i,D_i)$ for demand $D_i$. At zero share set capacity and service to zero without dividing. Core slices have positive minimum shares. Reject aggregate cell shares above one beyond tolerance.
- For each active cell use $P_{\rm BS}=P_0+a\sum_n p_{mn}$. Energy in joules equals summed station power times dt_s. Compute $\sum_i R_i\,dt/E$ for the step. Divide total bits by total energy across the run.
- Demand satisfaction equals total service divided by total demand. Compute Jain fairness on served rates for the n positive-demand slices as $J=(\sum_i R_i)^2/(n\sum_i R_i^2)$. Record NaN for zero denominators. allocatedShare sums assigned fractions per cell. Distinguish allocation from actual use.

## 3. Independent numerical check

Initialize the shared fixture and run this block.

~~~matlab
u_phys = [15;10;.50;.30];
kpi = evaluate_radio(u_phys,obs,cfg);
assert(norm(kpi.sinrLin-[3;1],inf)<1e-8)
assert(norm(kpi.capacity_bps-[1e6;3e5],inf)<1e-4)
assert(norm(kpi.served_bps-[1e6;2e5],inf)<1e-4)
assert(abs(kpi.allocatedShare-.8)<1e-8)
assert(abs(kpi.energy_J-10)<1e-8)
assert(abs(kpi.bitsPerJ-12000)<1e-6)
assert(abs(kpi.demandSatisfaction-1)<1e-8)
assert(abs(kpi.jain-9/13)<1e-8)
~~~

The first slice receives 500 kHz. Received power of $1.5\times10^{-9}$ W and noise of $5\times10^{-10}$ W give SINR 3. The second slice has 300,000 bit/s capacity and 200,000 bit/s demand. Together they deliver 120,000 bits in 0.1 s. The station draws 100 W, consuming 10 J and yielding 12,000 bits/J. The example satisfies all demand with 80% allocated bandwidth.

## 4. Acceptance tests

- [ ] Repeat the seed to recover identical demand and gains. Method order must leave KPIs unchanged.
- [ ] Confirm zero inter-cell interference for one cell. With three cells start at zero cross-gains and increase them with fixed demand and action. Raw capacity cannot increase.
- [ ] Test full, partial and zero overlap. Divide overlap by the transmitting slice’s share.
- [ ] Enforce service bounded by capacity and demand. Test zero demand, low allocation with full service and high congestion.
- [ ] Send A a units table and actual test results. Explain why demand satisfaction alone cannot demonstrate URLLC latency or reliability. Identify illustrative parameters as assumptions and avoid claims of field measurements.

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
