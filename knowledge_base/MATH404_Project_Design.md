# MATH 404 | Open RAN conflict arbiter

**Design record · 21 December 2026 · Course phase**

## The three project laws

1. Every mathematical component must have a clear justification that the team can explain independently of AI.
2. Every optional component must be removable without compromising the core project.
3. Every research claim must eventually be supported by a mathematical proof, experimental evidence, or an appropriate reference.

For each change, record its purpose, the assumption it needs, how to test it and what breaks if it is removed. Label untested performance claims as hypotheses. Each team member should be able to reproduce the worked example and explain one failure case.

## What the team is building

**Working title** — Black-Box Conflict Resolution for Multi-Vendor xApps in 5G Open RAN: A Linear and Quadratic Programming Approach

**Question** — Under identical resource constraints, how do absolute and squared disagreement affect sensitivity to faulty proposals, smoothness, response time and simulated network performance?

The arbiter resolves direct conflicts between simultaneous requests for shared controls. At each interval it sees proposals, operator settings and the previously executed action. The simulator owns channel state, traffic and xApp logic. Keep those inputs outside the solver. Agreement is measurable even when vendor objectives are inaccessible. The radio evaluation tests whether agreement translates into useful service.

**Course deliverable** — A complete LP and QP comparison, a KKT derivation and independent numerical check, a constrained robustness argument, and reproducible network experiments. The MILP can be disabled throughout. Course alignment remains provisional until the slides and rubric are checked. No performance targets below are measured results.

## Decisions and assumptions

| Item | Course decision | Consequence to check |
|---|---|---|
| Direct conflicts | All xApps propose the same ordered controls. | Indirect and implicit KPI conflicts remain outside the guarantee. |
| Physical meaning | Simulate slice transmit powers and continuous PRB shares separately. | Slice power is a modeling abstraction. A simulator run cannot establish E2 deployment compatibility. |
| Active slices | Use a positive power floor for each active slice. | Sleep, shutdown and activation energy are absent. The 5 W floor is a scenario value. |
| Resource budget | Allow unused capacity. Leave that fraction unassigned for this evaluation. | Report allocation alongside offered demand and service. An idle share alone cannot establish waste. |
| Time | Use the last **executed** decision for slew limits and smoothing. | Keep separate histories for each controller in closed-loop tests. |
| Analytical structure | Keep power and share budgets independent. | Preserves two separable projection blocks per cell. Document the absence of a power spectral density constraint. |
| Optional admission | Exclude individual proposals for one interval only. | Removing the MILP must leave every core run, table and plot usable. |

### Common notation and constraints

Use $M$ cells, $N$ slices per cell and $K$ applications. Stack all powers in cell-major order, then all shares in the same order. The physical vector $u=[p;s]$ has $d=2MN$ elements. For one cell the order is eMBB power, URLLC power, eMBB share, URLLC share. Store normalized proposals as columns $a_k$ of a $d\times K$ matrix. Write $x$ for the normalized decision, $v$ for its previous executed value and use fixed positive $w_k$ summing to one.

$$
x^p_{mn}=\frac{p_{mn}-P_{\min}}{P_{\max}-P_{\min}},\qquad
x^s_{mn}=s_{mn}.
$$

Use the inverse map before the radio evaluation. Check units and finite inputs at the boundary. For the course experiments generate normalized proposals within $[0,1]^d$ and allow some to violate the joint budgets. Flag malformed inputs separately. Document any clipping because it changes the fault experiment.

| Constraint | Physical form per cell | Example setting |
|---|---|---|
| C1 | $P_{\min}\le p_{mn}\le P_{\max}$ | 5 to 30 W |
| C2 | $\sum_n p_{mn}\le P_{\rm tot}$ | 40 W |
| C3 | $\sum_n s_{mn}\le1$ | Up to 100% |
| C4 | $s_{\min,n}\le s_{mn}\le1$ | 15% and 20% floors |
| C5 | $-\Delta_j\le x_j-v_j\le\Delta_j$ | 12 W or 35 percentage points per step, converted to normalized units |

Require $P_{\max}>P_{\min}$, $NP_{\min}\le P_{\rm tot}$, valid share floors summing to at most one, nonnegative step limits and a feasible initial action. Merge static bounds $L,U$ with slew limits to obtain $l=\max(L,v-\Delta)$ and $r=\min(U,v+\Delta)$. Each block has bounds $l\le x\le r$ and $\sum x_n\le B$. Power blocks use $B=(P_{\rm tot}-NP_{\min})/(P_{\max}-P_{\min})=1.2$ in the example. Share blocks use $B=1$. Call the full intersection $\mathcal U_t$.

**Feasibility proof.** With fixed physical limits, the previous feasible action obeys every static constraint and has zero step change. It witnesses a nonempty continuous feasible set at the next step. Induction starts at the validated initial action. Recheck feasibility whenever budgets change. Admission constraints require a separate check.

## Solvers and proof obligations

### Core A · Absolute disagreement

$$
\min_{x\in\mathcal U_t,e\ge0}\sum_{k,j} w_ke_{kj},
\qquad -e_{kj}\le x_j-a_{kj}\le e_{kj}.
$$

Each positive coefficient pushes its epigraph variable to the absolute residual. This is an exact LP representation of the disagreement objective. Wireless SINR remains in the simulator. Solve with MATLAB linprog. A feasible coordinatewise weighted median solves the LP. Coupled constraints may prevent that shortcut.

**Multiple optima.** Record the primary optimum. Where needed, minimize absolute movement from the last action subject to keeping the original cost within a declared tolerance of that optimum. Break remaining ties in a fixed coordinate order. Include secondary solves in timing. Test a two-proposal equal-weight interval with many minimizers.

**Conditional robustness proof.** Let $H$ denote reliable proposals, $\alpha$ the total remaining weight, $x_0$ any feasible reference and $D=\|x^*-x_0\|_1$. For reliable proposals the triangle inequality bounds each change in absolute loss from below by $D-2\|a_k-x_0\|_1$. For the rest it is at least $-D$. Optimality gives

$$
0\ge J(x^*)-J(x_0)\ge(1-2\alpha)D-2\sum_{k\in H}w_k\|a_k-x_0\|_1.
$$

For $\alpha<1/2$, divide by $1-2\alpha$ to bound $D$. Exact agreement of reliable proposals at $x_0$ forces $D=0$. This one-step result covers pure LP optima. An approximate solution requires adding its objective tolerance to the numerator. It does not automatically extend to admission, differing controller histories or QoS.

### Core B · Squared disagreement and the KKT check

$$
\min_{x\in\mathcal U_t}\sum_k w_k\|x-a_k\|_2^2+\rho\|x-v\|_2^2,\qquad \rho\ge0.
$$

For quadprog use $H=2(1+\rho)I$ and $f=-2(\sum_k w_k a_k+\rho v)$. Recompute the full objective when comparing implementations because the solver omits a constant. The Hessian is positive definite. Completing the square gives the Euclidean projection of $b=(\sum_k w_k a_k+\rho v)/(1+\rho)$. Compare LP with $\rho=0$ first. Then vary $\rho$ to isolate smoothing.

For each block minimize $\frac12\|x-b\|_2^2$. With lower, upper and budget multipliers $\mu,\nu,\lambda\ge0$, stationarity is $x-b-\mu+\nu+\lambda\mathbf1=0$. Complementary slackness gives

$$
x_i=\operatorname{clip}(b_i-\lambda,l_i,r_i),\quad
\mu_i=(l_i-b_i+\lambda)_+,\quad \nu_i=(b_i-\lambda-r_i)_+.
$$

If clipping at zero shift satisfies the budget, return it. Otherwise bisect the shift on $[0,\max_i(b_i-l_i)]$. Increase the lower endpoint if the sum exceeds the budget and return the feasible upper endpoint at tolerance. Check primal and dual feasibility, stationarity and complementary slackness in this scaled problem. A flat interval can yield several multipliers for one unique action. Compare actions and residuals. Report measured floating-point errors.

### Optional C · Joint admission

Use intlinprog with binary $y_k$ and positive exclusion fees $c_k=\tau d w_k$. Minimize $\sum_{kj}w_ke_{kj}+\sum_k c_k(1-y_k)$ with $e\ge0$, the shared continuous constraints and

$$
-M_{kj}(1-y_k)-e_{kj}\le x_j-a_{kj}\le e_{kj}+M_{kj}(1-y_k).
$$

Implement in four independently tested steps.

1. **Conditional residuals.** Use $M_{kj}=\max(|l_j-a_{kj}|,|r_j-a_{kj}|)$. This bound is tight for the box alone. Verify that forcing all admissions with no exclusions reproduces the LP cost.
2. **Fees.** Sweep $\tau$ and log who is excluded. A rejected proposal is evidence of disagreement or policy incompatibility. Use injected fault labels to measure detection performance separately.
3. **Feasible admission.** For one permitted rejection and no graph, set $K_{\min}=K-1$. With policy edges enforce $y_i+y_j\le1$ and $\sum y_k\ge K_{\min}$. Check that the graph permits that many simultaneous admissions. Flag infeasibility explicitly.
4. **Ties and runtime.** Record all optimal admission patterns on tiny cases by enumeration. Use the same movement tie-break among cost-equivalent actions. Log timeouts, incumbent feasibility, optimality gap and the continuous relaxation bound. Never label a timed-out incumbent exact.

## Implementation guide for the existing MATLAB work

Use these as interface recommendations. Map existing functions to them before adding files. No implementation changes are implied by this record.

~~~matlab
cfg.enableMILP = false;
sol = solve_xxx(U_prop, w, u_prev, cfg);
% U_prop is d-by-K, w is K-by-1, u_prev is d-by-1.
% Solver inputs and sol.action are normalized.
% sol.objective, sol.runtime_ms, sol.feasible, sol.exitflag, sol.admission
~~~

1. **Configuration and fixtures.** Validate dimensions, units, bounds, weights, seed, fault schedule and initial action. Store the run configuration and MATLAB version.
2. **Proposals.** Generate independent throughput, energy and fairness requests. Preserve clean and perturbed copies. Keep application internals private to the simulator.
3. **Shared constraints.** Construct bounds and budget rows once per solver state. Never couple the dependency on the MILP to the common builder.
4. **Solvers.** Register LP, QP and the analytical projection. The projection verifies the same QP. Enable admission only through the flag. Baselines are projected highest-priority selection and projected unweighted averaging. Equal weights with zero smoothing make the latter a QP equivalence check.
5. **Validation and execution.** Recompute costs and residuals independently. On failure log the failed solve. Reuse the previous action only if still feasible, tag the fallback, and keep failures in the report. Denormalize exactly once.
6. **Radio evaluation.** Use matched traffic and channel traces. Document PRB overlap, power distribution across assigned bandwidth, interference and noise bandwidth. Cap served traffic by demand. State the base-station power model before reporting bits/J. Model fractional shares consistently and separate any integer scheduling test.
7. **Outputs.** Save per-step records with method, seed, state, proposal data, fault labels, solver status, action, objective, time and KPIs. Build tables and plots from available methods. Run the full core workflow with the optional module absent.

**Suggested five-person split** — formulation and test fixtures, LP and optional MILP, QP and KKT, radio simulator and xApps, experiment automation and reporting. Integrate the common example first. Freeze a working core before spending remaining time on optional features.

## Evaluation at three levels

| Level | Main question | Measurements and checks |
|---|---|---|
| 1 · Optimization | Did each method solve its stated problem? | Maximum constraint residual, solver status, QP/KKT action difference, four KKT checks, runtime median/p95/p99 and missed deadlines. Add admission gaps only when enabled. |
| 2 · Arbitration | What changed when proposals changed? | Common absolute and squared disagreement for every method, fault deviation, total variation, recovery after a genuine demand change, exclusion frequency and correct/false exclusions when enabled. |
| 3 · Wireless | Did the resulting network serve users efficiently? | Delivered throughput, demand satisfaction, energy efficiency, fairness, allocated PRB share and unused share under load. Report resource compliance separately from measured service. |

For normalized actions use paired clean/fault runs and calculate

$$
D_{\rm fault}=\frac{\sum_t\|x_t^{\rm fault}-x_t^{\rm clean}\|_1}{Td},\qquad
TV=\frac{\sum_{t=2}^{T}\|x_t-x_{t-1}\|_1}{(T-1)d},\qquad
\eta_{\rm alloc}=\frac{\sum_{t,m,n}s_{mn}(t)}{TM}.
$$

First replay the same previous action and proposals across methods to isolate one-step sensitivity. Then let each method develop its own history on paired external traces. Report per-seed differences and uncertainty. Solver time alone does not establish end-to-end RIC latency.

**Suggested run order** — one-cell fixture, binding-budget and tie cases, ordinary conflicts, spikes and persistent drift, faulty weight below/at/above 0.5, a legitimate traffic step, then scaling. Start with 1 and 3 cells, 2 slices and 3/5/10/15 apps. Candidate settings are 100 ms, 1,000 steps, 30 paired seeds, $\rho\in\{0,0.1,0.2,0.5,1,2\}$ and $\tau\in\{0.05,0.1,0.2,0.3,0.5\}$. Pilot first and vary one factor at a time. These are proposed settings, subject to measured runtime.

## Regression fixture · one cell and two slices

Use proposals (30,10,0.80,0.20), (10,10,0.50,0.30), (15,25,0.40,0.60), weights (0.40,0.35,0.25) and prior action (20,15,0.55,0.45). Power entries are watts. Apply the example bounds above.

| Method | eMBB W | URLLC W | eMBB share | URLLC share |
|---|---:|---:|---:|---:|
| Projected highest priority | 30 | 10 | 80% | 20% |
| Pure LP | 15 | 10 | 50% | 30% |
| QP, zero smoothing | 19.25 | 13.75 | 59.50% | 33.50% |
| QP, smoothing 0.2 | 19.375 | 13.95833 | 58.75% | 35.41667% |

With $\tau=0.2$, at least two admissions and no graph, the costs for accepting all or excluding applications 1, 2, 3 respectively are 0.72, 0.62, 0.78, 0.62. Two optima use 20 W and 40 W. Verify both before tie-breaking. A separate binding-budget test projects (0.65,0.50) onto (0.575,0.425) when bounds permit. These are analytical test values awaiting MATLAB verification.

## Limitations and research after finals

- Full vectors assume all xApps control all coordinates. Extend to per-parameter masks and rederive the weighted projection, including unrequested coordinates.
- Uniform range normalization encodes equal numerical importance. Test parameter-specific scales and weights against measured service effects.
- Independent power and shares allow high power density on narrow allocations. Study a power spectral density cap and rederive the coupled solver.
- Active slices exclude sleep savings. Add activation decisions and state-dependent consumption only with a validated energy model.
- Test richer wireless models, scheduling granularity, realistic interfaces and stronger published baselines before deployment claims. Use the regional conference phase to select extensions supported by results.

## Evidence and reading

- [ETSI TS 104 301, Annex A](https://www.etsi.org/deliver/etsi_ts/104300_104399/104301/07.00.00_60/ts_104301v070000p.pdf) defines the conflict taxonomy.
- [PACIFISTA](https://arxiv.org/abs/2405.04395) motivates conflict profiling. Priority selection alone does not reproduce this framework.
- [xTRUCE preprint](https://arxiv.org/abs/2608.28532) provides related priority-aware safety arbitration. Avoid claiming novelty for safety alone.
- [Boyd and Vandenberghe](https://web.stanford.edu/~boyd/cvxbook/bv_cvxbook.pdf) cover convexity, epigraphs, KKT and projection.
- [Zhang et al.](https://doi.org/10.1016/j.jfranklin.2023.02.013) study quadratic switching costs. [5G energy modeling](https://www.ericsson.com/4ac64a/assets/local/reports-papers/how-5g-nr-can-reduce-network-energy-consumption.pdf) discusses sleep modes.
- Team source — Math404_Proposal_ORAN_Conflict_Arbiter.pdf, sections II–III, revised through the team design review. The course slides and grading rubric have not yet been assessed.
