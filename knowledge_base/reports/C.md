# Member C — Pure QP Numerical Reference, Analytical KKT & Verification

## 1. Scope and Mathematical Basis

This package implements the **Pure Weighted Quadratic Disagreement** arbiter under the v2 normalized interface, following [MATH404_C_Pure_QP_Analytical_Verification.md](../MATH404_C_Pure_QP_Analytical_Verification.md):

$$
\min_{x \in \mathcal{U}_t} \; J(x) = \sum_{k=1}^{K} w_k \|x - a_k\|_2^2, \qquad
\mathcal{U}_t = \{x \in \mathbb{R}^d : A x \le h,\; l \le x \le r\}.
$$

- **Pure QP only (no smoothing penalty):** The movement/smoothing term $\rho \|x - v\|_2^2$ is excluded. Hard per-step slew-rate limits remain strictly enforced through A's consolidated box bounds $[l, r]$. Any nonzero legacy `cfg.rho` is ignored for backward compatibility and logged in `sol.info.rhoIgnored`.
- **Standard QP equivalence:** Setting $b = U_{\text{prop}} w$, $H = 2I_d$, and $f = -2b$ yields identical primal solutions to $\min \frac{1}{2} x^T H x + f^T x$. Because `quadprog` omits $c = \sum_k w_k \|a_k\|_2^2$, `solve_qp` and `solve_kkt` both recompute the full unshifted objective $J(x) = \sum_k w_k \|x - a_k\|_2^2$.
- **Exact KKT and multiplier scaling:** Each disjoint cell-level power or PRB block minimizes $\sum_i (z_i - b_i)^2$ subject to $l_i \le z_i \le r_i$ and $\sum_i z_i \le B$. Solving the $\frac{1}{2}\|z - b\|_2^2$ subproblem via `project_blocks` yields shift $\theta \ge 0$ and clipped decision $z_i = \min(r_i, \max(l_i, b_i - \theta))$. Mapping back to the **unscaled** objective $J(x)$ multiplies dual variables by `2`:
  $$\lambda = 2\theta, \qquad \mu_i = 2\big[l_i - (b_i - \theta)\big]_+, \qquad \nu_i = 2\big[(b_i - \theta) - r_i\big]_+.$$

**AI-assisted consolidation disclosure:** Exact consolidation of static bounds $[L, U]$ and slew bounds $[v - \delta, v + \delta]$ into $l = \max(L, v-\delta)$, $r = \min(U, v+\delta)$, the accompanying derivations, and the prior Python/SciPy + active-face harness (`tests/verify_pure_qp_kkt.py`) were suggested/drafted with ChatGPT; standard convex optimization theory is used throughout without claiming novel theory.

---

## 2. Public MATLAB API & Contract

All files sit strictly inside `qp/`, `tests/`, `results/C/`, and `../knowledge_base/reports/C.md`:

| File | Public Signature / Purpose | Dependencies |
|---|---|---|
| `qp/solve_qp.m` | `sol = solve_qp(U_prop, w, u_prev, cfg)` | Optimization Toolbox (`quadprog`) |
| `qp/project_blocks.m` | `[x, info] = project_blocks(b, con, tol)` | Core MATLAB only (zero toolboxes) |
| `qp/solve_kkt.m` | `sol = solve_kkt(U_prop, w, u_prev, cfg)` | Core MATLAB only (`project_blocks`) |
| `qp/c_validate_inputs.m` | Shared v2 normalized input & layout validator | Core MATLAB only |
| `qp/c_kkt_residuals.m` | Independent 4-condition original-scale KKT checker | Core MATLAB only |
| `tests/test_C.m` | Zero-arg standalone unit & cross-check suite | `qp/` (`quadprog` optional w/ warning) |
| `tests/run_C_verification.m` | Saves CSV, MAT, log, and summary PNG under `results/C/` | `qp/`, `tests/` |

### Failure Semantics & Compatibility
- **Malformed inputs throw explicit named errors** (e.g., `qp:ProposalsOutOfRange`, `qp:WeightsDoNotSumToOne`, `qp:InvalidCellMajorLayout`, `project_blocks:InvalidPartition`). Inputs are never silently clipped, transposed, or renormalized.
- **Well-formed infeasible constraints** (`lb > ub` or `sum(lb_block) > B`) return `feasible = false`, `exitflag < 0`, `action = nan(d, 1)`, `objective = NaN`, `admission = []`, and an explicit diagnostic in `info.message` without falling back to `u_prev`.
- **Legacy `cfg.tol` struct handling:** If a legacy struct containing `.kkt` is passed, `c_validate_inputs` reads `.kkt` safely (or defaults to `1e-8`) and sets `info.legacyTolIgnored = true`; scalar numeric `cfg.tol` is used directly.

---

## 3. Verification Results

### 3A. Standalone MATLAB Execution (`MATLAB 26.1.0.3312084 (R2026a) Update 4`)

Run from `oran_blackbox_arbiter/`:

```matlab
addpath('qp','tests'); test_C
addpath('qp','tests'); run_C_verification
```

- **Solver options (`quadprog`):** `Display = 'off'`, `OptimalityTolerance = 1e-12`, `ConstraintTolerance = 1e-12`, `StepTolerance = 1e-12`.
- **Test coverage:**
  - `7/7` deterministic corner & block cases passed (active budget, budget + lower bound, upper bound w/ slack, flat multiplier interval, 3D block budget + upper bound, fixed coordinate zero slew, and tied bound sources + lifted original certificate).
  - Shared Pure-QP regression fixture passed: `action = [0.57; 0.35; 0.595; 0.335]`, `objective = 0.25135`.
  - Projected unweighted average equals Pure QP at uniform weights (`w = ones(K,1)/K`); legacy `cfg.rho = 0.20` and struct `cfg.tol` verified unused; nonfeasible joint proposals enforced cleanly.
  - `80/80` seeded random multi-cell cases (`RandStream('mt19937ar','Seed',20261223)`, `M in {1,3}`, `N in {2,3}`, `K in {3..6}`) passed, including `15` independent expanded `G*x <= c` `quadprog` solves (`no separate lb/ub`).
  - All contract, malformed-input, and well-formed infeasibility checks passed (`0` failures).

| Metric Across 80 Random MATLAB Cases | Measured Value | Declared Tolerance |
|---|---:|---:|
| Max action discrepancy `||x_quadprog - x_KKT||_inf` | `1.8647e-09` | `1e-6` |
| Max full objective difference `|J_quadprog - J_KKT|` | `2.4649e-11` | `1e-6` |
| Max `solve_kkt` consolidated 4-KKT residual | `1.1140e-13` | `1e-8` |
| Max `solve_qp` consolidated 4-KKT residual | `1.5802e-11` | `1e-8` |
| Max lifted 5-group original KKT residual (`G*x <= c`) | `1.1140e-13` | `1e-8` |
| Max expanded `quadprog(G*x<=c)` vs `solve_kkt` (`15` cases) | `3.4919e-10` | `1e-6` |

#### Per-Solve Elapsed Runtime (`ms`, after 1 warm-up call)
*(Includes validation, assembly, solve, objective recomputation, and internal KKT checks — not full RIC loop latency.)*

| Solver | Min (ms) | Median (ms) | p95 (ms) | p99 (ms) | Max (ms) |
|---|---:|---:|---:|---:|---:|
| `solve_kkt` (Analytical + Bisection) | `0.155` | `0.194` | `0.268` | `0.521` | `1.188` |
| `solve_qp` (`quadprog`) | `1.951` | `2.772` | `12.470` | `27.039` | `51.461` |

*(Note: `quadprog` max `51.461 ms` occurred on the first `M=3` (`d=12`) call after single-cell warm-up; steady multi-cell solves ran ~`2.5–3.5 ms`.)*

Saved MATLAB artifacts in `results/C/`:
- `results/C/c_verification_cases.csv`
- `results/C/c_verification_results.mat`
- `results/C/c_verification_summary.png`
- `results/C/test_C_log.txt`

### 3B. Prior Independent Python/SciPy + Active-Face Verification (Preserved)

Re-verified independently via `python oran_blackbox_arbiter/tests/verify_pure_qp_kkt.py` (Python `3.12.12`, NumPy `2.4.1`, SciPy `1.17.0`) -> `results/C/pure_qp_kkt_verification.json`:
- `88/88` cases passed (`8` hand fixtures + `80` seeded random cases, seed `20261223`), comparing analytical bisection against an exhaustive active-face oracle (`max error = 3.33e-16`), SciPy SLSQP (`1.54e-07`), consolidated KKT (`<= 4.44e-16`), and lifted 5-group original KKT (`<= 4.44e-16`). This certifies the mathematical formulation separately from MATLAB execution.

---

## 4. Limitations

1. **Solver correctness only:** Passing KKT and `quadprog` checks verifies mathematical optimality under normalized linear box/budget constraints; it makes no claim about wireless SINR, QoS, outlier robustness, or end-to-end E2 latency.
2. **Separable block assumption:** `project_blocks` relies on disjoint per-cell power and PRB sum constraints (`Aineq*x <= bineq`). Introducing coupled power-spectral-density or cross-cell constraints would invalidate per-block decomposition.
3. **Multiplier non-uniqueness:** At saturated box corners (flat $g(\theta) = B$ intervals), dual variables $(\theta, \lambda, \mu, \nu)$ need not be unique even though primal optimum $x^*$ is strictly unique.

---

## 5. Handoff to Member A

1. **Superseded regression expectation:** Update `tests/reference_case.m` and `tests/test_integration.m` for Pure QP (`rho = 0` or ignored):
   - Old (excluded extended QP, `rho=0.2`): `action = [0.575; 43/120; 0.5875; 17/48]`, `J = 0.2544583333333333`.
   - Current (**Pure QP**): **`action = [0.57; 0.35; 0.595; 0.335]`**, **`objective = 0.25135`** (physical: `[19.25 W; 13.75 W; 0.595; 0.335]`).
2. **Baselines projection helper:** Call `[x, info] = project_blocks(b, cfg.con, cfg.tol)` directly for Projected Priority (`b = U_prop(:, idx_max)`) and Projected Unweighted Average (`b = mean(U_prop, 2)`). Uniform-weight `solve_kkt` / `solve_qp` match `project_blocks(mean(U_prop, 2), cfg.con, cfg.tol)`.
3. **Independent run check from project root:** `addpath('qp','tests'); test_C`.
