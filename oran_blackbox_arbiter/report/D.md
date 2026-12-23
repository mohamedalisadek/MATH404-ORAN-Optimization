# D — Wireless simulation and network performance evaluation

## Role and interfaces

The arbiter optimizes agreement between normalized xApp proposals; D evaluates accepted physical actions independently. D neither optimizes decisions nor projects them onto constraints. A is responsible for feasibility, denormalization and gathering paired results.

Run in the MATLAB project root:

```matlab
addpath('radio','tests')
test_D
run_D_demo
```

The D-only functions are `trace = make_trace(cfg,seed)` and `kpi = evaluate_radio(u_phys,obs,cfg)`. See the Antigravity brief and the v2 D guide for all field names and shapes. No Optimization Toolbox is needed by D. The legacy configuration must not be used unchanged: the v2 radio fields and dt_s are required; D's own reference fixture supplies them.

## Model and assumptions

Each slice has one representative receiver. Cells reuse B Hz; slices within a cell have orthogonal contiguous continuous shares, ordered by slice index, with unused fractions left idle. The serving and interfering gains are linear power gains.

For slice i, W_i = B*s_i and S_i = p_i*g(i,m(i)). The interfering overlap between slices i and j equals max(0,min(end_i,end_j)-max(start_i,start_j)). Different-cell transmitter j contributes p_j*g(i,m(j))*overlap/s_j for s_j>0. The fraction uses the transmitting bandwidth because power is uniform over that band. The aggregate overlap-weighted interference is an approximation; there is no same-cell interference. Noise is N0*W_i. SINR is S_i/(I_i+noise_i), capacity is W_i*log2(1+SINR_i), and served traffic is min(capacity, demand). A zero-width slice transmits no signal/interference and receives zero service.

All configured cells are active and draw P0 + slope*sum(p) watts. Energy sums that draw over dt_s; bits/J uses total served bits divided by energy. In the zero-share edge case we charge commanded power, since the model has no sleep states. Demand satisfaction is aggregate service divided by demand; Jain fairness uses served rates of positive-demand slices only. Zero-denominator ratios are NaN. Allocated share is not actual utilization.

| Quantity | Unit |
|---|---|
| p, desired/received interference/noise, station power | W |
| N0 | W/Hz |
| W_i, B | Hz |
| Cell share and gain | Dimensionless |
| dt | s |
| capacity, served, demand | bit/s |
| energy | J |
| bitsPerJ | bit/J |
| satisfaction, Jain fairness | Dimensionless |

The seeded synthetic trace uses bounded demand/gain jitter, an illustrative cross-cell gain attenuation and light/congested/step scenarios. All trace assumptions are disclosed in make_trace.m and the Antigravity brief. They are not measured data or a calibrated standards-based link model.

## Analytical regression checks

With p=[15;10] W, s=[0.5;0.3], B=1 MHz, N0=1e-15 W/Hz, gains [1e-10;3e-11] and demands [1e6;2e5] bit/s:

| Quantity | Calculated expectation |
|---|---|
| SINR | [3;1] |
| Capacity | [1e6;3e5] bit/s |
| Served rates | [1e6;2e5] bit/s |
| Allocated / unused | 0.8 / 0.2 |
| Station power | 100 W |
| Energy at 0.1 s | 10 J |
| Delivered bits | 120,000 |
| Energy efficiency | 12,000 bits/J |
| Demand satisfaction | 1 |
| Jain | 9/13 = 0.6923076923 |

For the first slice, S=1.5e-9 W and noise=5e-10 W, so SINR=3. The asymmetric 3-cell overlap test has expected interference 8e-11 W for receiver 1 and 1.2e-10 W for receiver 2. These values were independently recalculated and match the expectations encoded in the test suite.

## Execution status (23 December 2026)

**Verified in MATLAB `26.1.0.3312084 (R2026a) Update 4`** from the repository root (`oran_blackbox_arbiter/`):

```matlab
addpath('radio','tests'); test_D; run_D_demo
```

- **Unit tests (`test_D`):** All **7 / 7 test groups passed**:
  1. One-cell hand calculation and idle share.
  2. Zero demand, zero shares, zero denominators.
  3. Cross-cell partial, full and zero overlap.
  4. Three active cells, interference monotonicity and demand step.
  5. Seed replay, method-order determinism and RNG isolation.
  6. Light load with idle share and congested service.
  7. Malformed physical inputs and aggregate budget rejected.
- **Standalone fixed-action demo (`run_D_demo`):** Executed cleanly across `T = 40` steps (`M = 3`, `N = 2`, `'step'` scenario with $3\times$ demand jump at step `21`, `seed = 42`, `dt_s = 0.1` s) and saved `120` measured rows under `results/D/`:
  - `results/D/fixed_action_trace.csv`
  - `results/D/fixed_action_trace.mat`
  - `results/D/fixed_action_comparison.png` *(note: MATLAB R2026a default dark desktop theme rendered dark subplot backgrounds inside the white figure; `tests/run_D_demo.m` was left untouched)*

### Measured fixed-action summary (`results/D/fixed_action_trace.csv`)

| Action | Pre-step (`1..20`) Served (Mbit/s) | Pre-step Satisfaction | Pre-step bits/J | Post-step (`21..40`) Served (Mbit/s) | Post-step Satisfaction | Post-step bits/J | Mean Alloc. Share |
|---|---:|---:|---:|---:|---:|---:|---:|
| `low_allocation` | 2.782 | 0.620 | 10,305 | 2.770 | 0.207 | 10,260 | 0.60 |
| `reference_allocation` | 3.680 | 0.819 | 12,266 | 3.692 | 0.275 | 12,306 | 0.80 |
| `high_allocation` | 4.353 | 0.969 | 12,092 | 4.829 | 0.360 | 13,413 | 1.00 |

*(These values are illustrative fixed-action benchmarks only, not LP/QP/KKT solver outputs.)*

## Limitations

The model omits discrete resource blocks, scheduling dynamics, modulation/coding granularity, beamforming, realistic intra-cell interference, power-bandwidth coupling and sleep states. Shannon capacity is a modelling estimate and demand satisfaction does not demonstrate URLLC latency or reliability. Fixed-action comparisons are illustrative, not evidence that LP or QP outperforms the other. Use paired external observations once A integrates the solvers.

Design basis: shared MATH404_Project_Design.md and MATH404_D_Wireless.md in MATH404_Team_Pack_v2. No additional deployment or field-performance claims are made.
