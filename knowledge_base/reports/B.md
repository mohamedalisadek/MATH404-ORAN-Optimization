# Member B: LP arbiter and robustness

## 1. Scope

`solve_lp` returns the feasible action with the smallest weighted absolute disagreement with all xApp proposals:

$$
\min_{x\in\mathcal U_t}\; J(x)=\sum_{k=1}^{K} w_k\|x-a_k\|_1,\qquad
\mathcal U_t=\{x: A_{\rm ineq}x\le b_{\rm ineq},\ l\le x\le r\}.
$$

It sees only proposals, weights, limits and the previous executed action. Channel gains, traffic and fault labels never enter it. The optional admission MILP is not implemented.

| File | Purpose |
|---|---|
| `lp/solve_lp.m` | Solver with tie rule and self-check |
| `lp/lp_cost.m` | Cost of an action, computed without a solver |
| `lp/b_validate_inputs.m` | Named `lp:*` errors for malformed input |
| `tests/test_B.m`, `tests/b_reference_case.m` | Acceptance tests and local fixture |
| `tests/run_B_verification.m` | Regenerates everything in `results/B/` |
| `results/B/plot_fault_sweep.m` | Redraws the figure from the saved CSV |

Run from `oran_blackbox_arbiter/`. Only `run_B_verification` uses another member's code (C's `solve_kkt`, for the comparison curve).

```matlab
addpath('lp','tests'); test_B
addpath('lp','tests'); run_B_verification
```

## 2. From absolute values to an LP

For each distance $|x_j-a_{jk}|$ add a variable $e_{jk}$ with

$$
x_j-e_{jk}\le a_{jk},\qquad -x_j-e_{jk}\le -a_{jk}.
$$

Together they say $e_{jk}\ge|x_j-a_{jk}|$. The objective $\sum_{k,j}w_ke_{jk}$ has strictly positive coefficients, so at an optimum every $e_{jk}$ equals its lower bound $|x_j-a_{jk}|$. The LP and the original problem therefore have the same optimal value and the same optimal actions.

**Hand check.** Without a binding budget, each coordinate is a weighted median. For power 1 the requests are 10 W (0.35), 15 W (0.25) and 30 W (0.40). Cumulative weight passes one half at 15 W. Moving right costs $0.60-0.40=0.20$ per unit and moving left costs $0.65-0.35=0.30$, so 15 W is optimal. All four medians are jointly feasible and give $x=(0.4,0.2,0.5,0.3)$ with $J=0.4(1)+0.35(0.2)+0.25(1)=0.72$.

## 3. Tie rule

An LP can have many optimal actions. Three LPs run in order, and each keeps the earlier optimal values within $10^{-8}$:

1. minimize $J(x)$;
2. minimize the movement $\|x-u_{\rm prev}\|_1$, using the same construction with variables $h_j$;
3. make $x_1$ as small as possible, then $x_2$, and so on.

All three stages run on every call.

**Why stage 3 is needed.** If all share requests are (0.65, 0.50) and the last shares were (0.50, 0.40), the shares (0.60, 0.40), (0.55, 0.45) and (0.50, 0.50) tie on cost (0.61) and on movement (0.50). Without stage 3 the solver's internal path decides.

**Why one LP is enough for stage 3.** It minimizes $\sum_j c_jx_j$ with $c=(d,d-1,\dots,1)/d$. Every budget row covers its own block of coordinates, so the problem separates by block. In one block with optimal budget price $\lambda$, an action is optimal exactly when each $x_j$ minimizes its own convex cost plus $\lambda x_j$ and complementary slackness holds. Each coordinate then has an interval of optimal values, so the optimal set is $\{p\le x\le q\}$ with $\sum x_j\le B$ or $\sum x_j=B$. Stage 2 minimizes a separable convex function over a set of that form and leaves another one. If the sum is not fixed, every coordinate takes its smallest value. If it is fixed, lowering one coordinate raises another by the same amount, and decreasing weights always favour lowering the earlier one. That is the coordinate-order rule. The argument relies on disjoint budget blocks, which `b_validate_inputs` enforces.

**Tolerances.** The slack ($10^{-8}$) must stay well above the `linprog` tolerance ($10^{-10}$). In development, with both at $10^{-9}$, `linprog` wrongly reported stage 3 as infeasible in 3 of 700 tie-heavy problems. With the final setting this did not happen in 2,000 further problems.

## 4. Robustness

Let $H$ be the healthy xApps, $\alpha$ the total weight of all others, $x_0$ any feasible reference and $D=\|x^*-x_0\|_1$.

1. For $k\in H$, the triangle inequality $D\le\|x^*-a_k\|_1+\|a_k-x_0\|_1$ gives $\|x^*-a_k\|_1-\|x_0-a_k\|_1\ge D-2\|a_k-x_0\|_1$.
2. For any other xApp the same difference is at least $-D$.
3. Weighting and adding, $J(x^*)-J(x_0)\ge(1-2\alpha)D-2\sum_{k\in H}w_k\|a_k-x_0\|_1$.
4. $x^*$ is optimal and $x_0$ is feasible, so the left side is at most zero:

$$
(1-2\alpha)\,D\le 2\sum_{k\in H}w_k\|a_k-x_0\|_1 .
$$

If $\alpha<\tfrac12$ and the healthy proposals all equal $x_0$, then $D=0$: the faulty xApps cannot move the decision. For a solution with cost within $\varepsilon$ of the optimum, add $\varepsilon$ to the right side. Here $\varepsilon\approx10^{-8}$.

**Counterexample at one half.** Two healthy xApps (0.25 each) request power 1 at 0.4 and the faulty one (0.50) requests 0.9. Every value between them costs 0.25, so the tie rule decides:

| Previous power 1 | 0.4 | 0.6 | 0.9 |
|---|---:|---:|---:|
| Selected power 1 | 0.4 | 0.6 | 0.9 |

The guarantee needs *strictly* less than one half.

## 5. Results

MATLAB 24.2.0.2740171 (R2024b) Update 1 with Optimization Toolbox, Windows 11. All 9 test groups pass ([log](../../oran_blackbox_arbiter/results/B/test_B_log.txt)).

| Check | Referee | Result |
|---|---|---|
| Fixture | Hand calculation | Action (0.4, 0.2, 0.5, 0.3), cost 0.72 |
| Binding share budget | Hand calculation | Share loss 0.15 |
| 100 grid problems, 1 and 3 cells, 51 with cost ties | Exhaustive search over all grid points | Worst action error 5.0e-8 |
| 80 random problems, 1 and 3 cells | Exact dual optimum, no solver | Worst cost gap 2.7e-15 |
| 60 closed-loop steps with moving limits | Constraint residual | No violation |
| 17 malformed inputs, 2 infeasible cases | Expected error or status | All handled |

![Fault sweep](../../oran_blackbox_arbiter/results/B/fault_sweep.png)

The faulty xApp requests 27.5 W instead of 15 W for power 1. Deviations are normalized L1 distances ([data](../../oran_blackbox_arbiter/results/B/fault_sweep.csv)).

| Faulty weight | 0.10 | 0.30 | 0.49 | 0.50 | 0.51 | 0.70 |
|---|---:|---:|---:|---:|---:|---:|
| LP, healthy agree | 0 | 0 | 0 | 0 (tie) | 0.500 | 0.500 |
| QP, healthy agree | 0.050 | 0.150 | 0.245 | 0.250 | 0.255 | 0.350 |
| LP distance from $x_0$, healthy differ by ±0.02 | 0.020 | 0.020 | 0.020 | 0.020 | 0.500 | 0.500 |
| Proved bound for that case | 0.045 | 0.070 | 1.020 | none | none | none |

Below one half the LP ignores the fault while the QP moves in proportion to its weight. Above one half the LP follows the faulty request completely and moves further than the QP.

**Runtime.** Complete `solve_lp` calls on random inputs, 200 per size, after one warm-up call ([data](../../oran_blackbox_arbiter/results/B/runtime_residuals.csv)):

| Cells / slices / xApps | Unknowns / rows | Median (ms) | p95 (ms) | p99 (ms) | Max (ms) |
|---|---:|---:|---:|---:|---:|
| 1 / 2 / 3 | 20 / 34 | 13.3 | 16.3 | 18.3 | 19.7 |
| 3 / 2 / 3 | 60 / 102 | 13.9 | 18.3 | 18.7 | 19.2 |
| 1 / 2 / 15 | 68 / 130 | 11.9 | 15.4 | 18.1 | 20.3 |
| 3 / 2 / 15 | 204 / 390 | 24.2 | 28.6 | 35.6 | 36.7 |

No timed call exceeded the 100 ms control interval. This is solver time only, on one laptop.

### Reading the integrated results

[Member A's experiments](A.md) raise two questions about the LP. Both follow from the weighted median. The numbers below use A's xApp rules at the base demand of 1 and 0.5 Mbit/s without random variation, scaled by 0.25 (light) or 3 (congestion).

**Why does the LP move when the faulty weight is below one half?** The zero-shift result needs healthy xApps that agree, and here they do not. One spike of the energy xApp (weight 0.35) in light traffic:

| Coordinate | Throughput (healthy) | Fairness (healthy) | Energy, before and after | LP before | LP after |
|---|---:|---:|---:|---:|---:|
| Power 1 | 0.600 | 0.362 | 0.140, 1 | 0.362 | 0.600 |
| Power 2 | 0.556 | 0.362 | 0.122, 1 | 0.362 | 0.556 |
| Share 1 | 0.520 | 0.373 | 0.240, 1 | 0.373 | 0.520 |
| Share 2 | 0.467 | 0.373 | 0.222, 1 | 0.373 | 0.467 |

The low energy request makes fairness the median. The spike makes throughput the median. The LP moves from one healthy request to the other, not to the faulty request. The shift is 0.168 per coordinate, equal to the mean peak that A measured.

This holds in general. Take a coordinate where neither a bound nor a budget is active. At a value above every healthy request, moving down lowers the cost at a rate of at least $(1-\alpha)-\alpha=1-2\alpha>0$, and the same argument applies below every healthy request. So for $\alpha<\tfrac12$ the LP value lies between the smallest and the largest healthy request.

**Why does the LP leave about 10% of the bandwidth unassigned under congestion?** For both shares the order is energy (0.35), fairness (0.25), throughput (0.40), so fairness is the weighted median. It requests $(0.7+0.3\bar L)/2$ per slice. With $L=(0.75,0.60)$ and $\bar L=0.675$ this is 0.451, or 0.9025 for the cell. A measured 0.90. The request fits the budget, and the objective gives no reward for assigning the rest. The QP averages in the larger throughput request, exceeds the budget and is projected back to exactly 1.

This explains the unassigned bandwidth. It does not show how much of the lower LP throughput comes from it.

To reproduce both (`scale` is 0.25 or 3):

```matlab
addpath('core','lp','qp','radio')
scale = 0.25;
[cfg,w,v] = default_config(1,3,1);
obs.demand_bps = scale*[1e6; 5e5];
U = propose_actions(obs,v,cfg);
for t = 1:3                                   % settle under the slew limits
    cfg.con = build_constraints(v,cfg);
    v = solve_lp(U,w,v,cfg).action;
end
spike = U;  spike(:,2) = 1;
cfg.con = build_constraints(v,cfg);
after = solve_lp(spike,w,v,cfg).action;
disp([U v after]), disp([sum(v(3:4)), sum(abs(after-v))/4])
```

## 6. Limitations

- The bound covers one LP decision. In a closed loop, clean and faulty runs build different histories and therefore different limits.
- Staying near the healthy proposals does not show that the network performs well. That needs the wireless evaluation.
- A distant proposal can be a legitimate minority request. The LP does not detect faults.
- When two actions differ in cost by a tiny rate $g$ per unit, the slack can move the action by about $10^{-8}/g$. The cost stays within about $10^{-8}$.
- The stage 3 argument needs separate budget blocks. A constraint coupling power and shares would need a new tie rule.

## 7. Handoff to A

- Call `sol = solve_lp(U_prop, w, u_prev, cfg)` with `cfg.con` rebuilt for each step. `exitflag` 1 means verified.
- `exitflag` 0 with `feasible` true means the cost is optimal but a tie stage stopped. The action is usable; log it.
- Negative `exitflag` returns a NaN action with the reason in `info.message`. Malformed input throws an `lp:*` error.
- Make one untimed call first. The first call in a session loads the toolbox and took about 1.8 s here.
- The QP rows at rho=0.2 in the shared guides are superseded by C's pure QP. The LP expectations are unchanged.
