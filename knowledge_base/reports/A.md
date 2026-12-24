# Member A: system integration and experiments

## 1. Scope

Member A connects B's LP, C's QP/KKT and D's radio model in one control loop, runs them under identical conditions, checks every action independently and compares the results. The active scope is LP against pure QP, with two projected baselines. There is no movement penalty and no smoothing experiment; the hard slew limits remain. The optional MILP is not implemented and is disabled.

| File | Purpose |
|---|---|
| `main.m` | One command: `single`, `pilot` or `full` |
| `core/default_config.m`, `core/build_constraints.m`, `core/to_physical.m` | Settings, limits, conversion to watts |
| `core/propose_actions.m`, `core/inject_fault.m` | Simulated xApps, faults on a copy |
| `core/run_baseline.m`, `core/check_action.m` | Baselines, independent feasibility check |
| `core/run_case.m`, `core/run_batch.m`, `core/summarize_runs.m` | One case, many cases, metrics |
| `results/A/plot_A.m` | Redraws all figures from the saved summaries |
| `tests/test_A.m`, `tests/test_integration.m` | Tests |

Run from `oran_blackbox_arbiter/`:

```matlab
main                    % reference case, prints the comparison table
main('pilot')           % about 2 minutes
main('full')            % all experiments and figures
main('full','plot')     % figures only, after checking that no run is missing
```

## 2. Architecture

At each step $t$, for each method separately:

1. limits $\mathcal U_t$ are built around the method's own previous action;
2. the xApps propose actions from D's observation;
3. a fault, if any, changes a copy of one proposal;
4. the method selects an action;
5. `check_action` tests it without trusting the solver;
6. the action is converted once to watts and evaluated by D's model;
7. it becomes the previous action of step $t+1$.

If a solver fails or returns an infeasible action, the step is logged and the previous action is used. Fault labels and the observation (traffic and channel gains) are not passed to a solver.

## 3. Equations

The LP is derived in [B's report](B.md), the QP and its KKT solution in [C's report](C.md) and the radio model in [D's report](D.md).

**Limits.** With $M$ cells, $N=2$ slices, $q=MN$ and $d=2q$, an action holds $q$ normalized powers and then $q$ shares:

$$
l=\max(\ell,\;u_{t-1}-\delta),\qquad r=\min(1,\;u_{t-1}+\delta),\qquad A_{\rm ineq}x\le b_{\rm ineq}.
$$

$\ell$ is 0 for power and the slice floor (0.15, 0.20) for shares. $\delta$ is $12/25=0.48$ for power and 0.35 for shares. Each cell has power cap $(40-2\cdot5)/25=1.2$ and share cap 1. Watts are $5+25x$.

**Every action stays feasible.** Suppose $u_{t-1}$ satisfies the floors, the range and the cell budgets. Then $l\le u_{t-1}\le r$, so $u_{t-1}\in\mathcal U_t$ and the set is not empty. Whatever is executed at step $t$ lies in $\mathcal U_t$: either a checked solution or $u_{t-1}$ itself. It therefore satisfies the same floors, range and budgets, which do not change with $t$. The initial action satisfies them, so the claim holds at every step by induction. This also shows that the fallback is always available. In code this holds up to the check tolerance of $10^{-8}$.

**Metrics.** For a fault run $x$ and its clean run $\bar x$ with the same seed:

$$
\text{mean deviation}=\frac{\sum_t\|x_t-\bar x_t\|_1}{Td},\quad
\text{peak deviation}=\max_t\frac{\|x_t-\bar x_t\|_1}{d},\quad
\text{TV}=\frac{\sum_{t\ge2}\|x_t-x_{t-1}\|_1}{(T-1)d}.
$$

A one-step spike divided by $T$ shrinks as $T$ grows, so spikes are compared by **peak** deviation.

## 4. Protocol

**Simulated xApps.** With $L=\text{demand}/(\text{demand}+1\,\text{MHz})$ per slice and $\bar L$ its cell mean:

| Role (default weight) | Power target | Share target |
|---|---|---|
| Throughput (0.40) | $0.5+0.5L$ | $0.4+0.6L$ |
| Energy (0.35) | $0.1+0.2L$ | $0.2+0.2L$ |
| Fairness (0.25) | $0.3+0.4\bar L$ | $(0.7+0.3\bar L)/2$ |

Each xApp proposes its full target; no smoothing is hidden inside it. For $K>3$ the roles repeat. Copies share the role's weight equally, and copy $r=0,1,\dots$ adds $0.02r$ to its target. The rules are illustrative, not taken from real xApps.

**Configuration.** Bandwidth 1 MHz, noise density $10^{-15}$ W/Hz, fixed power 50 W, power slope 2, control step 0.1 s. D's base demand is 1 and 0.5 Mbit/s for the two slices, with random changes of ±10% in demand and ±1 dB in gain. Every cell starts at powers (0.60, 0.40) and shares (0.55, 0.45). Seeds are 1–30, 1–10 (weights) and 1–3 (timing). Each method first solves up to 50 untimed warm-up steps per problem size.

**Scenarios.** Faults affect xApp 2 (energy) and start at step $T/2$. A spike sets its whole proposal to 1 for one step. A drift adds $2/T$ more per step until it reaches 1. The demand step triples the traffic at step $T/2+1$ and is a real change, not a fault. Light and congestion traffic are 0.25 and 3 times D's base demand.

| Part | Cells | $K$ | $T$ | Seeds | Content |
|---|---|---|---:|---:|---|
| Base | 1, 3 | 3 | 1000 | 30 | Clean, spike, drift under congestion; demand step |
| Light | 1, 3 | 3 | 1000 | 30 | Clean, spike, drift under light traffic |
| Weights | 1 | 3 | 100 | 10 | Spike, faulty weight 0.1, 0.3, 0.49, 0.5, 0.51, 0.7, both traffic levels |
| Timing | 1, 3 | 3, 5, 10, 15 | 1000 | 3 | Clean, congestion |

In the weight sweep the two healthy xApps share the remaining weight equally. Light traffic is an addition to the guide: a trial showed that the LP/QP ranking depends on the traffic level.

**Fairness.** All methods receive the same traces per seed, start from the same action and keep separate histories. QP and KKT are two implementations of one decision rule.

**Single-step sensitivity.** The weight sweep also repeats each fault run with every step starting from the *clean* run's previous action. This separates the direct effect of a fault from its accumulated effect.

## 5. Results

All **2,820** planned cases (2.28 million control steps) completed. This does not count warm-up or the extra clean and single-step runs of the weight sweep, which also had no failures.

| Check | Result |
|---|---|
| Solver failures, fallbacks, incomplete ties, undefined radio ratios | 0 |
| Largest constraint violation | $1.1\times10^{-14}$ (limit $10^{-8}$) |
| QP and KKT within $10^{-6}$ | **562 of 564** comparisons; largest difference $1.5\times10^{-6}$ |
| Steps over the 100 ms limit, timing part | 0 of 120,000 |

**The $10^{-6}$ target was missed twice**, both at 3 cells and $K=15$. At the worst step of each of these two runs, `quadprog` with tighter tolerances and a dense Hessian agreed with KKT to $6\times10^{-9}$ and differed from `solve_qp` by $1.5\times10^{-6}$. With the sparse Hessian that `solve_qp` uses, the agreement with KKT was $1.4\times10^{-7}$. Over all steps the two costs differed by at most $3\times10^{-11}$. This points to `quadprog` precision, not to a different decision rule. `results/A/check_qp_precision.m` repeats the check; its output is in `qp_precision.txt`.

### 5.1 Reference case

Printed by `main`; also in `results/A/test_log.txt`.

| Method | Normalized action | Weighted absolute | Weighted squared | bits/J |
|---|---|---:|---:|---:|
| Priority | [1, .2, .8, .2] | 0.920 | 0.519 | 9,231 |
| Average | [.533, .4, .567, .367] | 0.893 | 0.257 | 10,286 |
| LP | [.4, .2, .5, .3] | **0.720** | 0.313 | 12,000 |
| QP and KKT | [.57, .35, .595, .335] | 0.866 | **0.25135** | 10,345 |

Each optimizer is best on its own objective, as it should be.

### 5.2 Faults at default weights

Mean over 30 seeds. QP stands for both QP implementations.

| Cells | Traffic | Fault, metric | Average | LP | QP |
|---|---|---|---:|---:|---:|
| 1 | Congestion | Spike, peak | 0.0284 | 0.0388 | **0.0223** |
| 1 | Congestion | Drift, mean | 0.0126 | 0.0155 | **0.0100** |
| 3 | Congestion | Spike, peak | 0.0288 | 0.0394 | **0.0228** |
| 3 | Congestion | Drift, mean | 0.0126 | 0.0155 | **0.0100** |
| 1 | Light | Spike, peak | 0.188 | **0.168** | 0.180 |
| 1 | Light | Drift, mean | 0.0657 | **0.0598** | 0.0653 |
| 3 | Light | Spike, peak | 0.189 | **0.168** | 0.180 |
| 3 | Light | Drift, mean | 0.0657 | **0.0598** | 0.0653 |

**Neither loss is always more robust.** QP deviated less than LP under congestion and more under light traffic. The sign was the same in 30 of 30 seeds in each of the eight rows. Faults also move each of these three methods less under congestion. A likely reason is that less room is left for a larger request: in clean runs under congestion, average and QP assign all of the bandwidth and LP 90%, against about 74% under light traffic. This was not tested separately.

**Priority is left out on purpose.** Its deviation is exactly 0 because it copies xApp 1 and ignores the faulty xApp 2. If the followed xApp fails, it has no protection (section 5.3).

![Method comparison, one cell](../../oran_blackbox_arbiter/results/A/full/comparison_M1K3.png)

### 5.3 Weight of the faulty xApp

Peak deviation after a spike, one cell, 10 seeds:

| Faulty weight | 0.1 | 0.3 | 0.49 | 0.5 | 0.51 | 0.7 |
|---|---:|---:|---:|---:|---:|---:|
| Congestion: LP | 0.040 | 0.040 | 0.040 | 0.085 | **0.265** | 0.265 |
| Congestion: QP | 0.001 | 0.021 | 0.071 | 0.075 | 0.079 | 0.151 |
| Light: LP | 0.168 | 0.168 | 0.168 | 0.171 | **0.369** | 0.369 |
| Light: QP | 0.082 | 0.180 | 0.231 | 0.234 | 0.236 | 0.288 |

- **LP is flat below one half and jumps above it.** From 0.51 it does the same as priority following the faulty xApp. QP changes gradually.
- **LP's deviation below one half is not zero.** [B's guarantee](B.md) gives zero only if the healthy xApps agree. Here they want different actions, so the fault moves the weighted median between their requests.
- **Priority** switches from 0 to the full effect once the faulty xApp has the largest weight, which is above 1/3 here.

**At exactly 0.5, LP remembers the fault.** Mean deviation under congestion:

| Method | Closed loop | Single step |
|---|---:|---:|
| LP | 0.0216 | 0.00085 |
| QP | 0.00075 | 0.00075 |

Many actions then have equal LP cost, and B's tie rule keeps the one nearest the previous action. After the spike the previous action is the faulted one, so its effect persists although the fault is gone. This is about 25 times the single-step effect. In light traffic the two values are close (0.0020 and 0.0017). This extends B's one-step counterexample to a running system.

![Deviation against the faulty weight](../../oran_blackbox_arbiter/results/A/full/weights.png)

### 5.4 Network performance without faults

| Cells | Traffic | Metric | Priority | Average | LP | QP |
|---|---|---|---:|---:|---:|---:|
| 1 | Congestion | Served, Mbit/s | 1.839 | 1.750 | 1.682 | 1.768 |
| 1 | Congestion | kbit/J | 14.15 | 14.03 | 13.25 | 14.04 |
| 1 | Congestion | Demand satisfied | 0.410 | 0.390 | 0.375 | 0.394 |
| 1 | Congestion | Bandwidth assigned | 1.00 | 1.00 | **0.90** | 1.00 |
| 1 | Congestion | Jain index | 0.890 | 0.904 | 0.923 | 0.902 |
| 3 | Congestion | Served, Mbit/s | 5.029 | 4.804 | 4.585 | 4.851 |
| 3 | Congestion | Demand satisfied | 0.373 | 0.356 | 0.340 | 0.360 |
| 3 | Congestion | Bandwidth assigned | 1.00 | 1.00 | **0.90** | 1.00 |
| 3 | Congestion | kbit/J | 12.90 | 12.84 | 12.03 | 12.84 |
| 1 | Light | kbit/J | 2.93 | 3.55 | 3.53 | 3.51 |

Under congestion LP serves 4.9% (1 cell) and 5.5% (3 cells) less traffic than QP, but shares it slightly more evenly. LP leaves about 10% of the bandwidth unassigned, which is a likely contributor: its action follows a weighted median, and nothing in the objective rewards using the full budget. It also moves less: TV 0.0028 against 0.0039 for one cell. Under light traffic every method serves all demand. No method optimizes these radio metrics, so the differences follow from the simulated xApps.

During drift under congestion, served traffic *rises* for average, LP and QP because the faulty energy xApp asks for more. This is not a benefit of the fault in general.

**Response to a real demand change.** From the step of the change on, every coordinate was within 0.05 of its mean over the last 20% of the run, for every method (`responseSteps` 0 in every seed). The metric therefore does not separate the methods here.

### 5.5 Solver time

Mean of the per-seed values, in milliseconds. The limit is the 100 ms step.

| Cells, $K$ | LP median | LP p95 | LP p99 | QP median | QP p95 | QP p99 | KKT median | KKT p95 | KKT p99 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1, 3 | 6.48 | 7.46 | 9.00 | 1.49 | 1.69 | 2.25 | 0.073 | 0.086 | 0.107 |
| 1, 5 | 6.79 | 7.53 | 8.30 | 1.56 | 1.78 | 2.22 | 0.080 | 0.101 | 0.142 |
| 1, 10 | 7.37 | 8.27 | 9.00 | 1.49 | 1.72 | 1.94 | 0.074 | 0.090 | 0.126 |
| 1, 15 | 7.90 | 8.72 | 9.58 | 1.49 | 1.63 | 1.92 | 0.078 | 0.092 | 0.111 |
| 3, 3 | 7.52 | 8.25 | 9.00 | 1.65 | 1.84 | 2.14 | 0.098 | 0.116 | 0.158 |
| 3, 5 | 8.39 | 9.93 | 13.17 | 1.64 | 2.17 | 2.67 | 0.098 | 0.121 | 0.172 |
| 3, 10 | 10.23 | 11.94 | 13.88 | 1.65 | 2.01 | 2.56 | 0.099 | 0.121 | 0.167 |
| 3, 15 | 11.66 | 13.44 | 16.35 | 1.72 | 2.15 | 2.58 | 0.105 | 0.127 | 0.161 |

All methods meet the limit; the slowest single solve took 36 ms (LP). The median full-loop time is 0.12 to 0.44 ms above the median solver time. LP grows with $K$ because it has more variables, and it solves three LPs per call. QP depends on the proposals only through their weighted mean.

**These are the second set of timings.** In the first, two of the three seeds at 1 cell and $K=3$ were disturbed for about 30 seconds: the LP medians were 7.1, 18.1 and 6.4 ms. The cause is unknown. The whole timing part was repeated, not only the disturbed case. QP was affected too (seed 1 median 5.2 ms). For the seven other sizes the medians agree within 6%, but p95 and p99 differ by up to 26% and 46%, so with 3 seeds the tail values are only indicative. The slowest solve of the first set was 81 ms (LP, in the disturbed case), still below the limit. The first set is kept in `results/A/scaling_run1/`.

![Solver time](../../oran_blackbox_arbiter/results/A/full/runtime.png)

## 6. Tests

`test_A` (six files), `test_B`, `test_C`, `test_D` and `test_integration` passed in a new MATLAB session on December 24, 2026; see `results/A/test_log.txt`. They cover, among other things, a forced solver failure, reordered methods with identical results except timing, a binding budget, second-cell indexing and the block on exporting mock records.

## 7. Limitations

- Only xApp 2 fails, and only by asking for more.
- The xApps and radio values are simulated. No claim is made about a real network.
- The drift rate is $2/T$, so drift results depend on $T$.
- The weight sweep also re-splits the healthy weights. Its points are not the default weights with one value changed.
- The weight sweep uses one cell, $T=100$ and 10 seeds; timing uses 3 seeds.
- Only the timing part is valid for speed. Base, light and weight runs shared the PC, and 18 of their steps exceeded 100 ms (17 LP, 1 QP; 14 in one case). Do not use their time columns.
- `missedFraction` compares solver time, not full-loop time, with 100 ms.
- In `runs.csv`, `faultyWeight` is NaN for clean runs; in `summary.csv` it is always xApp 2's weight.
- No other member has reproduced these results.

## 8. Reproduction

Summaries, failure logs and figures are committed in `results/A/full/`. The raw step data (about 1 GB) is not: `main('full')` regenerates it. On the same MATLAB version, everything except the timings is determined by the seeds. The parts can also run separately, for example `main('full','base1')`. Run `scaling` with nothing else running.

~~~text
Role / version:        A, system integration and experiments, interface v2
Experiment code:       commit 1941d99
Dependencies:          Optimization Toolbox (R2026a has prctile in base MATLAB)
Run command:           main('full'), from oran_blackbox_arbiter/
MATLAB + toolboxes:    R2026a (26.1.0.3203278), Optimization Toolbox 26.1
Machine:               Intel Core i7-12700H, 16 GB RAM, Windows 11
Tests passed / failed: all / none
Results path:          results/A/full/, this report
Known limitations:     section 7; QP/KKT target missed in 2 of 564 comparisons
Reviewer:              none outside Member A's work
~~~
