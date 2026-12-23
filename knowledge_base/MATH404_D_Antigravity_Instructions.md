# Antigravity implementation brief — Member D ONLY

Project: MATH404 Open RAN Black-Box Conflict Arbiter
Target: MATLAB. Work inside `oran_blackbox_arbiter/` in the repository. This brief is self-contained for D. Read the shared design and interface guide if they exist, but do not change the interfaces. If D sources already exist, audit and test them against this brief; reuse correct code rather than starting over.

## 1. Project design and why D exists

Multiple independent 5G Open RAN xApps may request conflicting transmit powers and fractional PRB allocations for the same cells and slices. The proposed black-box arbiter cannot inspect their private objectives. At every decision interval, it receives only normalized proposals, positive operator weights summing to one, previous executed action and common feasibility constraints. All proposals describe the same ordered controls.

For M cells, N slices and K xApps, let q = M*N and d = 2*q. The physical action is a d-by-1 column, all q slice powers in watts followed by q fractional resource shares, both ordered by cell then slice. The normalized power is (p-Pmin)/(Pmax-Pmin); shares are unchanged. The common feasible set includes static per-slice bounds, per-cell sum-power and sum-share budgets, share floors and per-step movement limits relative to the last **executed** action. The share sum may be less than 1. Do not silently redistribute unused resources.

The two core arbitration models are:
- LP: minimize weighted absolute disagreement, sum_k w_k ||x-a_k||_1, using epigraph variables. It provides the baseline for the conditional robustness analysis.
- QP: minimize weighted squared disagreement plus movement penalty rho ||x-v||_2^2. Its unique solution can be independently verified through KKT-based bounded-simplex projection. QP and KKT are implementations of one model, not separate objectives.
- Optional MILP: allows proposal admission/exclusion. It is not needed for the core project.

Projected highest-priority and projected unweighted-mean selections are comparison baselines. All methods obey the same feasible set. The solver does not know channel gains, traffic demands, private xApp behavior or fault labels.

The intended evaluation has three levels: optimization correctness, arbitration robustness/stability, and wireless service outcomes. **D implements only the third level and supplies external observations.** It is not a solver and cannot modify the action proposed by the arbiter. Its purpose is to measure whether a feasible compromise also provides useful wireless service.

The team architecture is:
1. D creates a seeded external trace of demands and gains; A gives the same trace to every method.
2. A generates and perturbs xApp proposals and constructs the constraints.
3. B/C solve the optimization; A validates the result and converts it to physical units exactly once.
4. D deterministically evaluates the physical action under the current observation.
5. A saves/aggregates the metrics across time, methods and matched seeds.

The three project laws: justify every mathematical term independently of AI; keep optional components removable; support research claims with proof, experiment or appropriate reference. The course radio model is a transparent illustrative simulation, not a claim of measured 5G performance.

## 2. Direct instructions: implement only Member D

### Scope and boundaries

Implement, test and document D without requiring A, B or C to be available. Own only these paths:

- `radio/evaluate_radio.m`
- `radio/make_trace.m`
- `radio/d_validate_config.m` (optional small private-to-D helper)
- `radio/d_reference_case.m` (D-specific fixture, NOT A's reference_case)
- `tests/test_D.m`
- `tests/run_D_demo.m`
- `../knowledge_base/reports/D.md`
- `results/D/` (actual output of tests/demo)

Do not edit LP, QP, KKT, MILP, xApp policies, normalization, shared constraints, legacy setup/configuration or the main experiment runner. Do not implement features assigned to A. Use `addpath('radio','tests')` from the MATLAB project root. No Optimization Toolbox or third-party radio toolbox is required. Keep all random draws in the trace generator.

The shared pack v2 interface is authoritative for D even if the old implementation uses cfg.sim, cfg.P_min or other legacy names. Do not silently reinterpret the old simulator fields as v2 parameters or overwrite them. If A has not yet supplied v2 configuration, use the D-local fixture and inform A of the required fields.

### 2.1 Required API and types

```matlab
trace = make_trace(cfg,seed);          % T-by-1 struct array
obs = trace(t);
kpi = evaluate_radio(u_phys,obs,cfg); % no random draws or optimization
```

Required fields:

| Item | Shape and unit |
|---|---|
| cfg.M, cfg.N, cfg.T | Positive integers (cells, slices/cell, intervals); T used by trace generator |
| cfg.dt_s | Positive RIC interval, seconds |
| cfg.radio.B_Hz | Positive total bandwidth per cell, Hz |
| cfg.radio.N0_W_Hz | Positive effective noise PSD, W/Hz |
| cfg.radio.P0_W | Nonnegative constant active-cell power draw, W |
| cfg.radio.slope | Nonnegative linear PA/load coefficient, dimensionless |
| cfg.tol | Optional scalar numerical tolerance (default 1e-8); older struct tolerances are not used by D |
| obs.demand_bps | q-by-1 nonnegative finite offered traffic, bit/s |
| obs.gain | q-by-M nonnegative finite LINEAR power gain from transmitting cell m to receiver i |
| u_phys | 2q-by-1 finite real column [p;s]; p in W, s fractional |

Receiver i belongs to cell ceil(i/N). For M=3 and N=2, cell 2 slice 1 is index 3 in power and 9 in the full share block. Keep this ordering everywhere. Do not normalize/denormalize in D.

Required returned KPI fields:
- `sinrLin`, `capacity_bps`, `served_bps`: q-by-1 vectors
- `allocatedShare`: M-by-1
- `energy_J`, `bitsPerJ`, `demandSatisfaction`, `jain`: scalars
- Optional diagnostics: bandwidth_Hz, noise_W, signal_W, interference_W, stationPower_W, delivered_bits, unassignedShare.

Reject malformed, nonfinite or negative power/gain/demand/share inputs; reject shares above 1 or aggregate share above 1 beyond numerical tolerance. Do not project/repair actions. A independently checks the power budget, floors, slew constraints and solver feasibility.

### 2.2 Implement the deterministic radio evaluator

Use one representative receiver per slice. Slice resources are continuous fractions, not integer PRBs. Each cell reuses the same total band. Within each cell pack slices contiguously in slice order from normalized frequency 0. If slice i has share s_i, its start is the sum of preceding shares within its cell, its end is start+s_i, and W_i=B*s_i. Leave any remainder idle.

For each receiving slice i, compute received desired power S_i=p_i*g(i,m(i)). With different-cell transmitter slice j, define normalized overlap

    o_ij = max(0, min(end_i,end_j) - max(start_i,start_j))
    I_i  = sum_{j in other cells, s_j>0} p_j*g(i,m(j))*o_ij/s_j
    noise_i = N0*W_i
    SINR_i  = S_i/(I_i + noise_i)
    C_i     = W_i*log2(1+SINR_i)
    R_i     = min(C_i,D_i)

The overlap denominator is the TRANSMITTING share s_j, not the receiving share s_i. Justification: uniform transmit power spectral density means only the fraction o_ij/s_j of the foreign slice's power falls within the receiving slice. No intra-cell interference in this orthogonal model. Use an explicit zero-share branch: no RF signal, no interference generated by the zero-width slice, SINR/capacity/service zero for that receiver; avoid 0/0. Gains are already linear; convert dB only during trace generation.

Station power is P_BS,m=P0+slope*sum_n p_mn. All M cells are configured active: do not introduce sleep states. For a zero-share edge case, charge the commanded power in energy but do not model transmission in zero bandwidth. Positive share and power floors normally avoid this edge. Energy E = dt*sum_m P_BS,m; delivered bits = dt*sum_i R_i; bitsPerJ=delivered bits/E. Total demand satisfaction=sum_i R_i/sum_i D_i.

Jain fairness uses served rates for positive-demand slices only:

    jain = (sum R_i)^2 / (number of positive-demand slices * sum R_i^2)

Return NaN for ratios with zero denominator, including all-zero served rates in Jain fairness. A should count undefined metrics rather than substitute zero. Across a run, use SUM(delivered bits)/SUM(energy), not an unweighted mean of stepwise efficiencies. Report allocated shares and service separately. Do not interpret rate/demand satisfaction as URLLC latency/reliability.

### 2.3 Implement seeded external traces

Use a local MATLAB RandStream seeded once per trace, NOT inside each step and NOT in evaluate_radio. Do not disturb global RNG. Return T entries in order. Repeat the seed and settings for identical demand and gain arrays independent of solver selection/order.

Use the following illustrative default model unless a validated existing v2 implementation already has the same contract:
- q receiver rows, M transmitting-cell columns.
- Base offered rates per slice B/n, where n is the slice index within a cell.
- Base serving gain 1e-10/n^1.5, cross gain = serving gain/(1+4*abs(m-m_serving))^2.
- Uniform bounded demand jitter of +/-10%; uniform gain jitter of +/-1 dB, applied by multiplying base gain by 10^(jitter_dB/10).
- Light scenario multiplies base demand by 0.25, congestion by 3; step scenario starts at 1 and changes to 3 at step floor(T/2)+1.
- Optional overrides under cfg.radio: scenario, baseDemand_bps (q-by-1), baseGain (q-by-M), demandJitter, gainJitter_dB, stepIndex and stepMultiplier. Validate them. Preserve zero base gains and zero demands.

These are synthetic assumptions for controlled repeatable tests, not actual measurement, 3GPP-calibrated propagation or traffic models.

### 2.4 Independent reference fixture (implement exactly)

```matlab
cfg = struct('M',1,'N',2,'K',3,'T',1,'dt_s',0.1, ...
    'Pmin_W',5,'Pmax_W',30,'Ptot_W',40,'sMin',[.15;.20], ...
    'dp_W',12,'ds',.35,'rho',.2,'tol',1e-8,'enableMILP',false);
cfg.radio = struct('B_Hz',1e6,'N0_W_Hz',1e-15,'P0_W',50,'slope',2);
obs = struct('demand_bps',[1e6;2e5],'gain',[1e-10;3e-11]);
u_phys = [15;10;.50;.30];
k = evaluate_radio(u_phys,obs,cfg);
```

Independent expected values:
- SINR [3;1]; capacity [1e6;3e5] bit/s; served [1e6;2e5] bit/s.
- 0.8 allocated, 0.2 unassigned, 100 W total active-cell power.
- 10 J over 0.1 s, 120,000 delivered bits, 12,000 bits/J.
- Demand satisfaction 1; Jain fairness 9/13.
- Any inter-cell interference is zero in this fixture.

Derive the first SINR by hand: 15 W times 1e-10 divided by 500 kHz times 1e-15 W/Hz = 3. Repeat for slice 2.

### 2.5 Tests and standalone evidence

Create assert-based `test_D` with at least:
1. The exact hand-calculated fixture.
2. Zero demand, zero share, zero energy denominator and all-zero service.
3. Full, partial and zero overlap across cells, with hand-calculated interference. For three cells, use powers [10;10;12;8;5;5], shares [.4;.4;.6;.2;0;0]; receiver rows 1:2 have gain 1e-11 from cell 2 and zero from cell 3. Expected cross interference into row 1 = 8e-11 W, row 2 = 1.2e-10 W.
4. Three ACTIVE cells: increase only cross gains from zero to positive, keep action and demand fixed; capacities cannot increase. Service must not exceed demand or capacity. Check cell-major indices and energy sum.
5. Same seed reproducibility, different seed variation, RNG isolation, deterministic evaluator, independence of order; genuine traffic step.
6. Light load with full service despite unused shares, and congestion with unmet demand.
7. Negative, nonfinite, malformed inputs and aggregate share above one must fail explicitly.

Implement a separate `run_D_demo` that runs the same seeded three-cell trace over a small number of fixed **physical** actions, with a real traffic-demand step. Compare throughput, satisfaction, energy efficiency and assigned share using a saved CSV/MAT file and figure. Clearly label these actions as illustrative fixed allocations, NOT LP/QP/KKT results. Do not wait for other members' solvers and do not implement them.

### 2.6 Delivery and completion requirements

Run from the MATLAB project root:

```matlab
addpath('radio','tests')
test_D
run_D_demo
```

Save results from actual runs under results/D, and write ../knowledge_base/reports/D.md with equations, units, assumptions, hand calculation, actual test output and limitations. State MATLAB version and pass/fail honestly; if MATLAB is unavailable, do not claim tests ran. Disclose any failures, deviations or artifacts still missing.

Final handoff to A: share the two function signatures, required cfg.radio fields, observation and KPI structure, test command and output locations. A performs normalization/feasibility and cross-controller experiments. D does not alter A/B/C code. Stop when D's standalone tests and handoff are complete.
