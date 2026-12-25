# Comparison study: verdict on the proposal, and what to do instead

> **Status, 25 December 2026:** the four studies below have been carried out. The final numbers are in [reports/Comparison.md](reports/Comparison.md). Use those, not the prototype numbers on this page.

This reviews `Literature_Pipeline_Comparison_Proposal.md` (a draft that is not in this repository) and replaces it with a smaller plan. Every number marked *prototype* comes from a scratch copy of the merged project (MATLAB R2024b, 60 steps, 10 seeds, one cell unless stated). They show what to expect. They are not results to quote; run the final study for those.

## 1. Verdict

**Do not run the proposal as written.** Its goal is good and about a third of it is usable. Two of its four "faithful" pipelines are not what the cited papers do, one experiment cannot run, and several predictions turned out wrong when tested.

| Part | Verdict | Why |
|---|---|---|
| Function-handle contract | **Works** | All the prototype methods ran through `run_case` with no fallback. |
| Literature table (section 3) | **Keep, correct it** | Right way to treat GNN, xTRUCE and other systems we cannot rebuild. Several cells are wrong (section 2). |
| `pacifista_graph` | **Rename and simplify** | Not PACIFISTA. The answer never changes, so no solver is needed. |
| `rule_triage` | **Drop** | No cited paper uses this rule. Under heavy traffic it is identical to `priority`. |
| `xtruce_filter` | **Drop the name** | It is our existing `average`. xTRUCE ranks by priority; `average` ignores priority. |
| `unmanaged_clip` (B3) | **Cannot run as written** | The radio model rejects its actions in every heavy-traffic step. |
| `solve_milp` | **Leave out** | With the design settings it excludes an honest xApp in every clean step. |
| B2, faults on all three xApps | **Keep, extend** | The best idea in the proposal. It fixes a real gap in our results. |
| B4, 10 ms deadline | **Change** | 10 ms is the wrong limit, and our current LP often fails it. |

## 2. What was checked

### 2.1 Against the papers

| Proposal says | The paper says |
|---|---|
| PACIFISTA [2] admits a maximum-weight independent set | The words "independent set" and "integer program" do not appear in it. It profiles xApps offline, measures conflict severity, then deploys them greedily by priority while severity stays under a tolerance. It decides what to deploy, not the action at each step. |
| Adamczyk and Kliks [5] and Wadud [6], [10] switch the winner by a load threshold | None of them does. [5] uses fixed prioritization. [6] compares no mitigation, set back to default, energy first, mobility first, and QACM. [10] decides whether to tolerate, defer or mitigate a conflict from its cost and benefit. |
| xTRUCE [9] is an LLM negotiation stage plus a shield, so `average` stands in for it | The LLMs are the xApps. The arbiter is an optimization that satisfies priority classes in order and relaxes the xApps' targets, never the physical limits. |
| ETSI TS 104 301 is a "safety shield" | It is the Near-RT RIC architecture document. It defines conflict types; the words "safety shield" do not appear. |
| 10 ms is the control-loop deadline, counted in TTIs | The Near-RT range is 10 ms to 1 s (Polese et al. [1]), so 10 ms is its fastest end. Our declared interval is 100 ms. TTIs belong to the faster scheduler. |

### 2.2 Against our code (prototype)

| Prediction in the proposal | What happened |
|---|---|
| Unmanaged clipping breaks the power total and the step limits | Step limits were never broken, and the power total only in the one spike step. What it does break is the **share total**, in 100% of heavy-traffic steps, and `evaluate_radio` then stops with an error. The proposal does not list that limit. (It also calls the power total C3; it is C2.) |
| The conflict graph gives an adaptive admission | It always admits throughput and fairness, for K = 3, 5, 6, 10 and 15. It is "delete the energy xApp". |
| So energy faults show its weakness | A fault of the energy xApp has exactly zero effect on it, because that xApp is already deleted. |
| The rule breaks only if the selected xApp fails | It infers the load from the throughput xApp's own request, so that xApp can flip the rule even when it is not selected (shift 0.369 in light traffic). |
| The MILP drops the faulty xApp and is more robust | In clean runs it excluded throughput (heavy) or energy (light) in 100% of steps. A spike then changes who is excluded, and the action jumps: 0.265 against 0.042 for the LP in heavy traffic. It delivered 1.08 Mbit/s against 1.68. |
| The LP has "high" and the QP "moderate" fault resistance | Member A already measured the opposite in heavy traffic (30 of 30 seeds). |
| LP is fast enough at 10 ms | Not reliably. On this laptop the current LP took more than 10 ms in 26% of calls at the smallest size and in 100% with 15 xApps. On A's faster PC the median passes 10 ms at the two largest sizes. No call passed our own 100 ms limit. |

**The deeper problem:** the proposal writes down the conclusions first ("show how `lp` preserves...", "quantify `lp`'s immunity"). Write questions instead, and accept either answer.

## 3. What to do instead

Four small studies. Each one answers a question that our current results leave open.

| | Question | New code | Priority |
|---|---|---|---|
| **S1** | Can the LP be solved exactly without `linprog`, as KKT does for the QP? | One solver | Do first |
| **S2** | Does A's robustness result hold when *other* xApps fail, and when they ask for *too little*? | One fault type, one metric | Do |
| **S3** | How much of the LP's lost data comes from the bandwidth it leaves unused? | Six lines | Do |
| **S4** | How do we compare with what the papers really use? | Three tiny baselines, one table | Do if time allows |

Rules for all four:

- Ask the team first. The code is frozen and verified, so this needs everyone's agreement.
- Add files only. Put scripts in `experiments/` and outputs in `results/extra/`. Do not touch A's results.
- Same traces, seeds and start action for every method. Use A's sizes (1 and 3 cells), not 2 or 4, so results can be compared.
- Never name a method after a paper unless it does what the paper does.

---

### S1. An exact LP solver without `linprog`

**Why it matters.** It removes the LP's biggest weakness, gives a second independent proof that `solve_lp` is right, and mirrors C's `quadprog` and KKT pair. It is also LP duality used for something real.

**Idea.** Each budget covers its own group of numbers, so solve one group at a time. Put a *price* on the budget. For a given price, each number has its own best value: a weighted median, shifted down by the price. If the medians fit the budget, the price is zero. If not, raise the price until they fit. Only a few prices matter (one per partial sum of weights), so search those.

At the right price each number has a range of equally good values. The tie rule is then direct: go as close as possible to the last action, and if the total is still wrong, adjust in coordinate order.

Save as `lp/solve_lp_price.m`:

```matlab
function sol = solve_lp_price(U_prop, w, u_prev, cfg)
% SOLVE_LP_PRICE  Exact LP arbiter by budget prices. No toolbox needed.
%   Same problem, tie rule and sol fields as solve_lp.
    t0 = tic;
    [U_prop, w, u_prev, con, tol] = b_validate_inputs(U_prop, w, u_prev, cfg);
    d = size(U_prop, 1);
    [S, order] = sort(U_prop, 2);                 % requests in increasing order
    W = cumsum(reshape(w(order), size(S)), 2);    % and their cumulative weight
    x = zeros(d, 1);
    price = zeros(size(con.bineq));
    bound = 0;
    for r = 1:numel(con.bineq)
        j = find(con.Aineq(r, :));
        lo = con.lb(j);  hi = con.ub(j);  B = con.bineq(r);
        if any(lo > hi) || sum(lo) > B + 1e-9
            sol = result(nan(d, 1), NaN, t0, -2, sprintf('Infeasible: budget row %d.', r), price, NaN, tol);
            return;
        end
        [p, q] = bestRange(S(j, :), W(j, :), lo, hi, 0);
        tight = sum(p) > B + 1e-12;
        if tight                                  % smallest price that fits the budget
            list = unique(1 - 2*W(j, :));
            list = [reshape(list(list > 1e-12), [], 1); 1];
            a = 1;  b = numel(list);
            while a < b
                m = floor((a + b)/2);
                if sum(bestRange(S(j, :), W(j, :), lo, hi, list(m))) <= B + 1e-12
                    b = m;
                else
                    a = m + 1;
                end
            end
            price(r) = list(a);
            [p, q] = bestRange(S(j, :), W(j, :), lo, hi, price(r));
        end
        bound = bound + sum(abs(p - U_prop(j, :))*w + price(r)*p) - price(r)*B;

        y = min(max(u_prev(j), p), q);            % tie rule: least movement
        extra = sum(y) - B;
        if extra > 0                              % then shrink the first coordinates
            for i = 1:numel(j)
                cut = min(extra, y(i) - p(i));  y(i) = y(i) - cut;  extra = extra - cut;
            end
        elseif tight                              % or grow the last ones
            for i = numel(j):-1:1
                add = min(-extra, q(i) - y(i));  y(i) = y(i) + add;  extra = extra + add;
            end
        end
        x(j) = y;
    end
    J = lp_cost(x, U_prop, w);
    sol = result(x, J, t0, 1, 'Solved: cost equals the dual bound.', price, J - bound, tol);
    if abs(J - bound) > 1e-9
        sol = result(nan(d, 1), NaN, t0, -3, 'Verification failed: duality gap.', price, J - bound, tol);
    end
end

function [p, q] = bestRange(S, W, lo, hi, price)
% Smallest and largest minimizer of sum_k w_k*|x-a_k| + price*x on [lo,hi].
    half = (1 - price)/2;
    p = lo;  q = hi;
    for i = 1:numel(lo)
        if half > 1e-12
            p(i) = min(max(S(i, find(W(i, :) >= half - 1e-12, 1)), lo(i)), hi(i));
        end
        q(i) = min(max(S(i, find(W(i, :) > half + 1e-12, 1)), lo(i)), hi(i));
    end
end

function sol = result(x, J, t0, flag, message, price, gap, tol)
    info = struct('method', 'lp_price', 'message', message, 'price', price, ...
        'dualityGap', gap, 'tol', tol);
    sol = struct('action', x, 'objective', J, 'runtime_ms', toc(t0)*1000, ...
        'feasible', flag == 1, 'exitflag', flag, 'admission', [], 'info', info);
end
```

**Accept it only if** it matches brute force on tie-heavy grid problems, matches `solve_lp` within 1e-4 per action and 1e-7 in cost on random ones, has a duality gap below 1e-9, and handles the same bad inputs as `test_B`.

Allow 1e-4 on actions because `solve_lp` keeps a 1e-8 slack, which can move a nearly tied action slightly. The price method has no slack and is the more exact of the two.

**Prototype.** The code above, copied from this file, passes all 9 groups of `test_B` (with only the `linprog`-specific fields swapped) and matches brute force on 3,000 more grid problems (largest error 3e-16). Median time including input checks, nothing else running:

| Cells, xApps | `solve_lp` | Price method | KKT |
|---|---:|---:|---:|
| 1, 3 | 9.4 ms | 0.26 ms | 0.20 ms |
| 3, 3 | 10.8 ms | 0.36 ms | 0.23 ms |
| 3, 15 | 24.5 ms | 0.38 ms | 0.20 ms |

Keep `solve_lp` as the reference. Report the two as one method with two implementations, as for the QP.

---

### S2. A fairer fault test

**The gap.** So far only the energy xApp fails, and only by asking for *more*. Member A lists both as limitations.

**Design.** Every xApp in turn (3), asking for everything or for nothing (2), in heavy and light traffic (2), for one step, with 1 and 3 cells. Methods: LP, QP (use `kkt`), average, priority.

Asking for nothing needs one new fault type. `inject_fault.m` belongs to A, so ask A to add it:

```matlab
% accept the kind 'low' next to 'spike', active for one step only
if strcmp(fault.kind, 'low')
    U_fault(:, k) = 0;
end
```

`run_batch` always makes xApp 2 fail, so write a small runner that calls `run_case` directly with `fault.xapp = 1, 2, 3`.

**Measure two things.**

1. *Shift*, as A does: the largest change against the clean run.
2. *Distance outside the honest range*, new. This is what your theorem is about: did the faulty xApp push the action beyond what any honest xApp asked for?

```matlab
honest = U(:, setdiff(1:K, faulty));                       % U at the fault step
above = max(0, x - max(honest, [], 2));
below = max(0, min(honest, [], 2) - x);
outside = sum(above + below) / numel(x);
```

Never report shift alone. A method that ignores every xApp and keeps a fixed action scores a perfect zero.

A budget can push any method below the honest range, because everyone may have to give something up. Report steps with an active budget separately.

**Prototype, largest shift.** Columns are the xApp that fails: throughput, energy, fairness.

| Traffic | Method | Asks for everything | Asks for nothing | Worst |
|---|---|---|---|---:|
| Heavy | LP | 0.000, 0.040, 0.042 | 0.226, 0.000, 0.226 | **0.226** |
| Heavy | QP | 0.029, 0.023, 0.020 | 0.302, 0.074, 0.102 | 0.302 |
| Light | LP | 0.000, 0.167, 0.167 | 0.187, 0.000, 0.187 | **0.187** |
| Light | QP | 0.149, 0.181, 0.144 | 0.207, 0.063, 0.092 | 0.207 |

| Outside the honest range, worst case | LP | QP |
|---|---:|---:|
| Heavy traffic | **0.000** | 0.058 |
| Light traffic | **0.000** | 0.151 |

**Reading it.** The LP never left the honest range in any prototype case. Its worst shift was smaller than the QP's in both traffic levels, in 10 of 10 seeds. But it is not better everywhere. When fairness asks for nothing, the QP moves less than half as much, and averaged over all six faults the two are nearly equal in heavy traffic (0.089 against 0.092). Say all of it.

---

### S3. Where the lost data goes

**The gap.** Under heavy traffic the LP delivers about 5% less than the QP and leaves 10% of the bandwidth unused. A's report calls the unused part "a likely contributor". Test it.

**Method.** Take the LP action and hand out the unused bandwidth in proportion to the shares:

```matlab
function sol = lp_fill(U_prop, w, u_prev, cfg)
% LP action, then unassigned bandwidth shared out in proportion.
    sol = solve_lp_price(U_prop, w, u_prev, cfg);
    if ~sol.feasible, return; end
    x = sol.action;  M = size(cfg.con.Aineq, 1)/2;
    for r = M+1:2*M
        j = find(cfg.con.Aineq(r, :));
        x(j) = min(x(j)*cfg.con.bineq(r)/sum(x(j)), cfg.con.ub(j));
    end
    sol.action = x;
    sol.objective = lp_cost(x, U_prop, w);
end
```

**Prototype, heavy traffic.**

| | LP | LP + fill | QP |
|---|---:|---:|---:|
| Delivered, 1 cell (Mbit/s) | 1.678 | 1.756 | 1.764 |
| Delivered, 3 cells (Mbit/s) | 4.577 | 4.819 | 4.842 |
| Bandwidth assigned | 90% | 100% | 100% |
| Worst shift, 1 cell | 0.226 | **0.178** | 0.302 |

Filling the bandwidth closes about 90% of the gap to the QP, so the unused bandwidth is the main cause.

**Be careful with the claim.** `lp_fill` is no longer the LP optimum, and it can leave the honest range (0.025 in heavy and 0.063 in light traffic), so the theorem does not cover it. Present it as an explanation and a possible extension, not as "our LP".

---

### S4. Literature, done honestly

**Baselines that match a cited paper.** All are one line plus C's projection.

| Name in our tables | What it does | Matches |
|---|---|---|
| `priority` (exists) | The highest-weight xApp wins | Static prioritization in [5]; "mobility first" in [6] |
| `energy_first` | xApp 2 always wins | "Energy first" in [6] |
| `hold_default` | Always the default action | "Set back to default" in [6] |
| `exclude_energy` | Weighted mean without xApp 2 | *Inspired by* deployment-time exclusion as in [2]. Not PACIFISTA. |

```matlab
target = U_prop(:, 2);                                    % energy_first
target = u_default;                                       % hold_default
target = U_prop(:, [1 3])*w([1 3])/sum(w([1 3]));         % exclude_energy, K = 3
[x, info] = project_blocks(target, cfg.con, cfg.tol);
```

These papers control handover and transmit-power settings in other simulators. Our versions copy the *decision rule*, not the paper. Do not compare our numbers with theirs.

**Corrected table for the report.**

| Work | What it decides | What it needs to know | In our study |
|---|---|---|---|
| PACIFISTA [2] | Which xApps to deploy | Offline profiles of each xApp | Table only |
| Adamczyk, Kliks [5] | Which xApp wins | A priority order | `priority` |
| Wadud et al. [6] | One transmit-power value | Priorities; QACM also needs service targets | `priority`, `energy_first`, `hold_default` |
| GNN work [7], [8] | Finds or predicts conflicts, no action | Training data | Table only |
| xTRUCE [9] | A safe action, by priority class | Each xApp's service targets | Table only |
| Triage [10] | Tolerate, defer or mitigate | Cost and benefit estimates | Table only |
| **Ours (LP, QP)** | The action, every step | Only the requests and weights | Full study |

The last row is our real point of difference: **we need only the requests.** That is a fair claim, and it needs no simulation to defend.

## 4. Tried and not recommended

- **MILP admission.** See section 2.2. With the design settings it removes honest xApps. It would need its fee retuned on separate data first.
- **Huber loss** (a mix of LP and QP). Tested at three settings. It was better against some faults and clearly worse against others (heavy traffic, fairness fails: 0.086 to 0.186, against 0.042 for the LP and 0.020 for the QP). Interesting later, not a clear win now.
- **Rebuilding xTRUCE, QACM or PACIFISTA.** They need service models, targets or profiles that our black-box setup deliberately does not have.

## 5. Order of work

1. Show this page to the team and agree on the scope. If time is short, do S1 and S2 only.
2. S1: add the solver and a `test_B_price.m`. Time it with nothing else running.
3. Ask A for the `low` fault type. Re-run A's tests after the change.
4. Write one runner for S2, S3 and S4: 1 and 3 cells, 3 xApps, heavy and light, 30 seeds. With the price method this is minutes, not hours.
5. Save one CSV row per run. Report the mean, the smallest and largest seed, and in how many seeds each method was better.
6. Write the report section, including every result that goes against the LP.

**Before anyone quotes a number:** it comes from the final run and not from this page, the script is in the repo, and a second person has re-run it.

## 6. What you will be able to say

If the final runs agree with the prototypes:

- The LP can be solved exactly in well under a millisecond, and two independent methods agree.
- With a faulty xApp below half the weight, the LP stayed inside the range of the honest requests in every test. The QP did not.
- The LP's lower throughput under heavy traffic comes mostly from bandwidth it leaves unassigned, and this can be fixed.
- Neither loss is best against every fault.

Do not say that we beat PACIFISTA, xTRUCE or any other published system. We have not tested them.

## Sources

Reference numbers follow the technical report. Checked for this review: [1] [Polese et al.](https://arxiv.org/abs/2202.01032), [2] [PACIFISTA](https://arxiv.org/abs/2405.04395), [5] [Adamczyk and Kliks](https://arxiv.org/abs/2305.07117), [6] [Wadud et al.](https://arxiv.org/abs/2411.03326), [7] [Zolghadr et al.](https://arxiv.org/abs/2412.14119) and [8] [Al Shami et al.](https://arxiv.org/abs/2503.03523) (abstracts only), [9] [xTRUCE](https://arxiv.org/abs/2608.28532), [10] [Triage](https://arxiv.org/abs/2610.15310), and [ETSI TS 104 301](https://www.etsi.org/deliver/etsi_ts/104300_104399/104301/07.00.00_60/ts_104301v070000p.pdf) (title and a word search). Read [2], [6] and [9] yourself before citing them.
