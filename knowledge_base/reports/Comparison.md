# Supplementary comparison (bonus)

This study was added after the main project was verified. It answers four questions that the main results leave open. It changes no earlier result, and all of its files are separate.

1. Can the LP be solved exactly without `linprog`, as KKT does for the QP?
2. Do the robustness results hold when other xApps fail, and when they ask for too little?
3. How much of the LP's lower throughput comes from bandwidth it leaves unassigned?
4. How do both methods compare with simple rules found in the literature?

| File | Purpose |
|---|---|
| `lp/solve_lp_price.m` | Exact LP solver from budget prices |
| `experiments/compare_case.m` | Closed loop with a one-step fault of any xApp, in either direction |
| `experiments/lp_fill.m`, `experiments/simple_rule.m` | Diagnostic variant and literature rules |
| `experiments/run_comparison.m`, `experiments/plot_comparison.m` | Study and figures |
| `tests/test_comparison.m` | Tests |
| `results/extra/` | All tables and figures |

Run from `oran_blackbox_arbiter/`:

```matlab
addpath('tests');       test_comparison
addpath('experiments'); run_comparison
```

`tests/test_B.m` now takes an optional solver, so `test_B(@solve_lp_price)` runs the same nine groups on the new solver. `test_B` alone behaves as before.

## 1. Exact LP without a solver

Each budget covers its own block of coordinates, so each block is solved alone. For one block with limits $l,r$ and budget $B$, put a price $\pi\ge0$ on the budget and minimize

$$
g(\pi)=\min_{l\le x\le r}\ \sum_j\Big(\sum_kw_k|x_j-a_{jk}|+\pi x_j\Big)-\pi B .
$$

For feasible $x$ the added term $\pi(\sum_jx_j-B)$ is not positive, so $g(\pi)$ never exceeds the optimal cost. LP strong duality says that the best price reaches it.

For a fixed price the coordinates separate. Just right of $x$, the slope of one coordinate is $2W_j(x)-1+\pi$, where $W_j(x)$ is the weight of the requests at or below $x$. The best values therefore form an interval $[p_j(\pi),q_j(\pi)]$. It starts at the first request whose cumulative weight reaches $(1-\pi)/2$. With $\pi=0$ this is the weighted median. The optimal price is the smallest one with $\sum_jp_j(\pi)\le B$. Only the values $1-2W$ for partial sums $W$ can matter, so a binary search over them is exact.

At that price, the optimal actions are all $x$ with $p\le x\le q$ that fit the budget, using it exactly if $\pi>0$. The tie rule of `solve_lp` follows directly: move $u_{\rm prev}$ into $[p,q]$, then shrink the first coordinates or grow the last ones until the budget holds.

**Evidence.** The solver passes all nine `test_B` groups. That includes 100 tie-heavy grid problems against exhaustive search (worst action error 1.7e-16). On 2,000 random problems its cost equals its dual bound within 1.4e-15. It differs from `solve_lp` by at most 5e-7 per action and 1e-8 in cost, which is the tie slack of `solve_lp`.

Median time per decision, 500 calls per size, nothing else running ([data](../../oran_blackbox_arbiter/results/extra/solver_comparison.csv)):

| Cells, xApps | LP, `linprog` | LP, prices | QP, `quadprog` | QP, KKT |
|---|---:|---:|---:|---:|
| 1, 3 | 9.60 ms | 0.30 ms | 2.03 ms | 0.19 ms |
| 3, 3 | 10.53 ms | 0.42 ms | 2.07 ms | 0.21 ms |
| 1, 15 | 11.69 ms | 0.30 ms | 1.94 ms | 0.17 ms |
| 3, 15 | 24.82 ms | 0.44 ms | 2.03 ms | 0.20 ms |

One of the 2,000 `linprog` calls took 153 ms and missed the 100 ms interval. No call of the price solver took more than 7.3 ms.

![Solver time](../../oran_blackbox_arbiter/results/extra/solver_time.png)

## 2. Faults of every xApp, in both directions

**Protocol.** One-step faults at step 50 of 100. Each xApp fails in turn and asks for everything (1) or for nothing (0). Light and heavy traffic, 1 and 3 cells, 30 seeds, 8 methods: 6,720 runs without a solver failure. The traces, xApps, limits and radio model are those of the main study. The LP is solved with prices.

Largest shift per coordinate against the clean run, one cell, mean over 30 seeds. Three cells give the same values within 0.001.

| Traffic | Fault | LP | QP | Smaller in all 30 seeds |
|---|---|---:|---:|---|
| Heavy | Throughput asks for everything | 0.000 | 0.029 | LP |
| Heavy | Throughput asks for nothing | 0.226 | 0.302 | LP |
| Heavy | Energy asks for everything | 0.040 | 0.023 | QP |
| Heavy | Energy asks for nothing | 0.000 | 0.074 | LP |
| Heavy | Fairness asks for everything | 0.041 | 0.020 | QP |
| Heavy | Fairness asks for nothing | 0.226 | 0.102 | QP |
| Light | Throughput asks for everything | 0.000 | 0.149 | LP |
| Light | Throughput asks for nothing | 0.187 | 0.207 | LP |
| Light | Energy asks for everything | 0.168 | 0.180 | LP |
| Light | Energy asks for nothing | 0.000 | 0.063 | LP |
| Light | Fairness asks for everything | 0.168 | 0.144 | QP |
| Light | Fairness asks for nothing | 0.187 | 0.092 | QP |

The worst case over all six faults is smaller for the LP in both traffic levels, in all 30 seeds (0.226 against 0.302 and 0.187 against 0.207). Averaged over the six faults the two are close in heavy traffic (0.089 against 0.092), and the LP is lower in light traffic (0.118 against 0.139).

The LP does not react at all when an xApp moves further to the side where it already is. The throughput xApp already makes the largest request, so asking for more does not change the median.

**Distance outside the healthy range.** This measures how far, per coordinate, the action at the fault step lies beyond every healthy request.

| Worst fault, one cell | LP | QP |
|---|---:|---:|
| Heavy traffic | 0.000 | 0.058 |
| Light traffic | 0.000 | 0.151 |

The LP value was exactly zero in all 720 LP fault runs. [Member B's report](B.md) proves this for coordinates without an active limit. In these runs it also held when a budget was active.

![Faults](../../oran_blackbox_arbiter/results/extra/faults.png)

## 3. Why the LP delivers less data

`lp_fill` takes the LP action and hands out the unassigned bandwidth in proportion to the LP shares. Heavy traffic, no faults:

| | LP | LP + fill | QP |
|---|---:|---:|---:|
| Served, 1 cell (Mbit/s) | 1.680 | 1.759 | 1.767 |
| Served, 3 cells (Mbit/s) | 4.583 | 4.826 | 4.849 |
| Bandwidth assigned | 0.90 | 1.00 | 1.00 |
| Jain index, 1 cell | 0.922 | 0.918 | 0.902 |

Filling closes 91% of the gap between LP and QP (90.5% to 92.0% over the seeds). Most of the loss therefore comes from unassigned bandwidth. The filled action never served more than the QP.

`lp_fill` is a diagnostic. It is not the LP optimum, and it left the healthy range by up to 0.064, so the robustness theorem does not cover it.

## 4. Simple rules from the literature

| Rule | Source of the idea | Worst shift, heavy / light | Served, heavy (Mbit/s) |
|---|---|---:|---:|
| `priority` | Static prioritization, Adamczyk and Kliks 2023 | 0.391 / 0.394 | 1.838 |
| `energy_first` | "Prioritized ES", Wadud et al. 2024 | 0.265 / 0.369 | 1.082 |
| `hold_default` | "Set back to default", Wadud et al. 2024 | 0.000 / 0.000 | 1.724 |
| `exclude_energy` | Inspired by exclusion at deployment time | 0.346 / 0.314 | 1.822 |
| LP | This project | 0.226 / 0.187 | 1.680 |
| QP | This project | 0.302 / 0.207 | 1.767 |

- Fixed priority and exclusion are immune to the xApps they ignore and most exposed to the one they follow.
- `hold_default` shows why shift alone is a poor measure. It ignores every request and scores a perfect zero.

These rules copy a decision idea into our simulator. They are not the published systems, which control other parameters in other simulators, and our numbers must not be compared with theirs. `exclude_energy` is not PACIFISTA, which profiles xApps offline and decides which ones to deploy. PACIFISTA, QACM and xTRUCE need profiles, performance models or service targets that a black-box arbiter does not have, so they were not rebuilt.

## 5. Limitations

- Faults last one step and take only the two extreme values.
- Healthy xApps always hold more than half of the weight here (0.60 to 0.75).
- The xApps, traffic and radio are simulated. No claim is made about a real network.
- The timing comes from one laptop with MATLAB R2024b.
