# Antigravity implementation brief — Member C ONLY (Pure QP + Analytical KKT)

**MATH404 | Open RAN Black-Box Conflict Arbiter | 23 December 2026**

## 0. Read this first — scope, priorities, and existing evidence

Implement and verify Member C completely in MATLAB. The user will provide this brief together with **MATH404_C_Pure_QP_Analytical_Verification.md**. That companion document is the mathematical authority for this phase. Read it in full, especially Sections 2–6 (original and consolidated KKT derivations, multiplier scaling, clipping and bisection, proof, tested cases). It already includes actual independent Python/SciPy and exhaustive active-face verification evidence: 88 cases passed, and both original/consolidated KKT certificates were checked. Do **not** confuse that evidence with a completed MATLAB cross-verification.

**Latest scope decision overrides older team-pack guides:** implement PURE quadratic disagreement only, with NO smoothing/movement penalty in the objective. The hard slew-rate limits are kept through the shared constraint bounds. Do not implement extended QP, rho sweeps, MILP, or other members' work. Treat a legacy cfg.rho field as ignored metadata for compatibility (document that it is unused; tests must prove nonzero legacy rho does not change the pure-QP result). Set rho=0 or omit rho from new fixtures. In old v2 documents, the rho=0 reference values are current; the rho=0.2 expectations and smoothing experiments are stale. Notify A of that interface/scope distinction; do not edit A's integration files.

AI-assistance disclosure: the companion document records that ChatGPT suggested applying exact static/slew constraint consolidation to this project, drafted the mathematical derivations, and wrote/executed the independent verification harness. Preserve that attribution and distinguish what was independently reproduced by the student, what was authored/implemented by AI, and what was actually measured. Do not claim novel mathematical theory. The standard QP, KKT and clipping/projected solution address the same problem.

## 1. Project design and Member C's role

An Open RAN conflict arbiter receives simultaneous normalized proposals from independent xApps that control the same transmit powers and continuous resource shares. It cannot inspect vendor-private xApp objectives. The arbiter chooses one feasible compromise using operator weights. The experiment compares:
- LP: weighted absolute disagreement (Member B).
- Pure QP: weighted squared disagreement (Member C).
- Analytical KKT-based specialized solver: an independent solution to the SAME pure QP, not a third model.
- Projected highest-priority and unweighted-mean baselines (Member A uses Member C's projection helper).
- Wireless evaluation (Member D), which receives executed physical actions only.

For M cells and N slices, let q=MN, d=2q, K xApps. The action vector consists of all q powers followed by all q resource shares; both halves are in cell-major order. The normalized power is (p-Pmin)/(Pmax-Pmin), and share is unchanged. A owns normalization, physical constraints, slew-rate limits, configuration, xApp proposals, and integration. D owns traffic, gains, and KPIs. The arbiter must not consume demands, radio channel gains, fault labels or private xApp objectives.

Five physical constraint groups: C1 static power bounds; C2 per-cell power budget; C3 per-cell share budget (sum <= 1, unused capacity allowed); C4 share floors and caps; C5 hard per-step slew limits on each coordinate relative to the previous executed action. Member A supplies the exact intersection of static and slew bounds as l,r and the independent cell budgets as A*x <= h. The C solver consumes that already-normalized set; it must not denormalize, reconstruct or change it.

For normalized proposals a_k and positive weights w_k summing to one:

    J(x) = sum_k w_k ||x-a_k||_2^2
    b = U_prop*w
    H = 2*I_d
    f = -2*b
    x* = argmin 0.5*x'*H*x + f'*x subject to A*x <= h, l <= x <= r.

The additive constant c=sum_k w_k||a_k||^2 does not affect x* but must be restored when reporting the objective. H is positive definite; feasible x* is unique. Independently, the same x* is the Euclidean projection of b onto the constraint set. The KKT-derived block formula and bisection in Section 4 below provide analytical verification.

## 2. Work boundary and required files

Work in `oran_blackbox_arbiter/` (if an uploaded folder is used, preserve its project-relative structure). Inspect existing code and reuse correct mathematical logic when appropriate. The old `core/solve_model2_kkt.m` and `core/check_kkt_residuals.m` may contain useful bisection/residual routines, but their legacy interfaces may take physical actions, normalize internally, use cfg.rho or output sol.u_tilde. They are NOT the v2 public API. Do not call a legacy routine unadapted, double-normalize, or change its behavior for other existing callers. Implement the new API under qp/.

Create or complete only Member C's paths:

~~~text
qp/
  solve_qp.m              % Independent numerical reference (quadprog)
  project_blocks.m        % General bounded-block projection; used by A and C
  solve_kkt.m             % Pure-QP analytical solver using project_blocks
  ...                     % C-only helpers as necessary (validation, objective, residuals)
tests/
  test_C.m                % Standalone acceptance + cross-validation, zero arguments
  run_C_verification.m    % Optional separate evidence/timing runner if useful
results/C/
  ...                     % Actual comparison data, KKT residuals, test log, figure
../knowledge_base/reports/C.md               % Concise final implementation and measured-evidence handoff
~~~

Preserve existing `tests/verify_pure_qp_kkt.py` and `results/C/pure_qp_kkt_verification.json` if present; these are prior mathematical-verification evidence, not MATLAB outputs. Do not overwrite them with solver results. Preserve the companion mathematical MD.

Do not edit A's main, shared fixture, core configuration, constraints, normalization, runner or experiments; B's LP/MILP files; D's radio code; or their tests/reports. Do not require A, B, D or Integration to be finished. Use a local test fixture until A supplies `reference_case`. Do not depend on other members' files or results. Do not create ZIP archives or change unrelated repository files.

## 3. Exact shared MATLAB API

Implement the currently agreed signatures (do not rename):

~~~matlab
sol = solve_qp(U_prop,w,u_prev,cfg);
sol = solve_kkt(U_prop,w,u_prev,cfg);
[x,info] = project_blocks(b,con,tol);
~~~

Shapes and units:
- `U_prop`: d-by-K finite real normalized matrix; columns are xApp proposals. Individual coordinates must be in [0,1]; proposals may violate aggregate constraints.
- `w`: K-by-1 finite real strictly positive, summing to one (tolerance for floating-point sum only; reject incorrect weights, do not silently renormalize).
- `u_prev`: d-by-1 normalized finite real previous executed action. Kept for API consistency and input validation; the PURE objective does **not** use it. Its slew restriction is already reflected in cfg.con. Do not recompute bounds in C.
- `cfg.con.lb`, `cfg.con.ub`: d-by-1 effective lower/upper bounds.
- `cfg.con.Aineq`, `cfg.con.bineq`: 2M-by-d and 2M-by-1. First M rows are power blocks, next M rows are share blocks. Rows contain ones on their group and zeros elsewhere; each coordinate belongs to exactly one block. All supplied constraints are in normalized units.
- `cfg.M, cfg.N, cfg.K`: positive integers when supplied; validate consistency with the dimensions and documented cell-major ordering. Require the correct group layout for public solver inputs. Projection helper can handle arbitrary disjoint binary groups with a finite cap vector and general finite b, for standalone block tests.
- `cfg.tol`: positive scalar numerical tolerance (default 1e-8 if absent; do not mistakenly read a legacy tolerance struct as a number; document any legacy handling).
- `project_blocks` accepts a finite real column b which need not be in [0,1]; unlike xApp inputs it is a projection target. It accepts a `con` struct directly, not cfg; validate its shape and disjoint 0/1 partition. It returns the same coordinate ordering.

Validate malformed inputs explicitly (invalid dimensions, nonfinite values, nonpositive weights, sum of weights not one, nonnormalized U or v, invalid or overlapping budget rows). Do not silently transpose, clip or rescale inputs to fix defects. A well-formed but infeasible constraint set (l>r, or a block's sum of l exceeds its cap) must be reported as infeasible, not repaired. For normalized solver inputs require box limits within [0,1] up to declared numerical tolerance. The A-provided feasible set is authoritative. C must not implement fallback actions; A handles fallback.

Required public solution struct, both solvers:

~~~matlab
sol.action       % d-by-1 normalized action
sol.objective    % full J, not quadprog fval and not projection-only cost
sol.runtime_ms   % measured elapsed time, including model assembly and internal checks
sol.feasible     % logical primal feasibility of returned action
sol.exitflag     % 1 verified success; 0 early termination before verification; negative failure
sol.admission    % [] (continuous methods)
sol.info         % diagnostics, method, raw solver exitflag where available, message
~~~

For an unavailable/invalid solution return action=nan(d,1), objective=NaN, feasible=false, exitflag <=0, admission=[], runtime_ms nonnegative, info.message. Malformed programming inputs may throw an explicit named error; tests must distinguish malformed input from well-formed infeasibility. Never claim success just because a numerical solver returned a vector; check finite values, all constraints, objective and required residuals. Do not silently replace the solution with u_prev; keep failures visible. If cfg.rho is nonzero legacy metadata, record that it was ignored if helpful, but never modify the mathematical model.

## 4. Direct implementation instructions

### 4.1 Part 1 — numerical reference: solve_qp.m

Implement this FIRST; it is the independent MATLAB numerical reference. Optimization Toolbox's quadprog is required by this function, not by project_blocks or solve_kkt.

1. Validate inputs and constraint structure. Detect malformed/infeasible sets explicitly.
2. Compute b=U_prop*w, H=2*eye(d) (or sparse eye), f=-2*b.
3. Call quadprog with original compact QP constraints directly:

~~~matlab
opts = optimoptions('quadprog','Display','off');
[x,fval,rawflag,output,lambdaQP] = ...
    quadprog(H,f,cfg.con.Aineq,cfg.con.bineq,[],[], ...
             cfg.con.lb,cfg.con.ub,[],opts);
~~~

Set compatible solver tolerances where supported by the installed MATLAB release, record options and version, and do not make an unsupported accuracy claim. Preserve rawflag/output. Do not call project_blocks or solve_kkt anywhere inside this numerical solution path.
4. After verified success recompute full objective directly from all proposals:

~~~matlab
J = sum(w'.*sum((x-U_prop).^2,1));
c = sum(w'.*sum(U_prop.^2,1));
% fval+c should agree with J within a declared numerical tolerance.
~~~

Use the same full J for both solvers; no smoothing term anywhere.
5. Independently compute primal feasibility, and KKT residuals using quadprog multipliers (`lambdaQP.ineqlin`, `lambdaQP.lower`, `lambdaQP.upper`) with the original scale. Use a documented tolerance (e.g. 1e-6 for cross-comparison, 1e-8 for internal residuals if achieved). If the numerical method fails the configured checks, report rather than hiding it or relaxing thresholds after seeing data. Record a reproducible numerical status.
6. Time the entire solve including validation, assembly, solver, objective and diagnostics. An absent Optimization Toolbox must produce a clear blocker/failure, not switch to analytical projection and falsely call it quadprog.

### 4.2 Part 2 — production project_blocks.m

Implement the mathematically verified clipping/bisection method. It must NOT call quadprog, linprog, optimization toolbox, or numerical minimizers. For each group row, let i=find(Aineq(row,:)==1), target b_i, bounds l_i,r_i, cap B=bineq(row). As the groups are disjoint, solve each independently and place results back into x at the same indices.

For each block:
1. Check every l<=r and sum(l)<=B (within documented feasibility tolerance; do not claim exact feasibility for an inconsistent set). Report invalid blocks rather than returning a fallback.
2. Evaluate z=clip(b,l,r) where clip(z,l,r)=min(r,max(l,z)). If the sum is <=B, return it with theta=0. Equality may be active with zero multiplier; do not infer strictly positive lambda merely because the equality holds.
3. Otherwise search theta in [0,max(0,max(b-l))]. Prove/recognize that the upper endpoint clips every coordinate at l, and the clipped sum is continuous and non-increasing. Implement bisection:

~~~matlab
lo = 0; hi = max(0,max(b_block-l_block));
for it = 1:maxIter
    mid = (lo+hi)/2;
    z = min(r_block,max(l_block,b_block-mid));
    if sum(z)>B
        lo=mid;
    else
        hi=mid;
    end
    if hi-lo <= tol
        break
    end
end
theta = hi;
z = min(r_block,max(l_block,b_block-theta));
~~~

Use the feasible upper endpoint, not an arbitrary midpoint. Set and document an iteration cap (e.g. 80) and use a reasonably tight internal tolerance consistent with requested KKT/objective tolerances. Detect stalled bisection roundoff and residual failures. If lower floors imply a binding equality with roundoff only, preserve explicit tolerance handling without altering inputs.
4. Do not require a unique multiplier: a flat interval can yield several valid theta values but only one primal optimum. Handle singleton blocks, fixed coordinates l=r, zero slack and all-active cases.
5. Return info including `converged` (logical), `feasible`, `theta` (one shift per row), `lambda` (alias of theta for legacy/guide compatibility, clearly documented as projection-scale), `iterations` per row, `message`, and optionally diagnostic residuals. Remember that these are shifts for the half-squared-distance projection, NOT the original QP multiplier. If no valid projection is found, return a NaN vector and converged=false, with explanation.
6. A will call project_blocks to project highest-priority and unweighted-mean target vectors. The API must not be tied to QP proposal matrix, weights, cfg, radio, or an optional solver.

### 4.3 Part 3 — analytical solution: solve_kkt.m

Implement the PURE QP using b=U_prop*w and project_blocks(b,cfg.con,tol). When projection succeeds, reconstruct multipliers for the ORIGINAL unscaled objective as derived in the companion MD:

~~~matlab
theta = projectionInfo.theta;    % one shift per budget row
lambda = 2*theta;                % actual budget multiplier
shift = cfg.con.Aineq'*theta;   % row shift assigned per coordinate
z = b-shift;
mu = 2*max(cfg.con.lb-z,0);      % actual lower multipliers
nu = 2*max(z-cfg.con.ub,0);      % actual upper multipliers
~~~

Critical: the factor TWO is required because the original objective is sum(w*||x-a||^2), not 0.5*||x-b||^2. Do not return a projection-scale multiplier as an original-objective multiplier. Return original multipliers in sol.info.lambda, sol.info.mu, sol.info.nu and projection shift separately in sol.info.theta.

Calculate the four residuals using the original objective gradient and independent recomputation:

~~~matlab
A = cfg.con.Aineq; h = cfg.con.bineq;
l = cfg.con.lb; r = cfg.con.ub;
primal = max([0; l-x; x-r; A*x-h]);
dual = max([0; -lambda; -mu; -nu]);
stationarity = norm(2*(x-b)+A'*lambda-mu+nu,inf);
complementarity = max(abs([lambda.*(A*x-h);mu.*(l-x);nu.*(x-r)]));
~~~

Include residual struct, maximum residual, projection status/iterations, b, original-scale multipliers, full J and timing. Fail loudly if any required certificate check fails. The same true cost formula as numerical solve_qp must be used. No hidden call to quadprog in this method; assert/test that analytical projection and solve_kkt can execute with Optimization Toolbox absent.

### 4.4 Original-five-constraint certificate verification

The consolidated KKT is the chosen implementation for clarity (AI-assisted design suggestion). The companion MD proves exact equivalence to the original five constraint groups, including how to split each compact multiplier back into static/slew multipliers. A's public cfg.con contains only effective bounds, so do NOT change this contract or require original static bounds for production solve_kkt.

For the standalone shared fixture and test cases that supply original L,U,v,delta separately, verify the original certificate:
- Static lower wins when L_j >= v_j-delta_j; assign mu_j to it and zero to slew lower. Otherwise assign mu_j to slew lower.
- Static upper wins when U_j <= v_j+delta_j; assign nu_j to it and zero to slew upper. Otherwise assign nu_j to slew upper.
- Ties: assigning all to static is a deterministic valid split. Budget multipliers unchanged.
- With explicit original G=[-I;I;-I;I;A] and c=[-L;U;delta-v;v+delta;h], use the lifted multiplier vector y and test primal/dual feasibility, stationarity 2*(x-b)+G'*y and complementarity y.*(G*x-c).
- In MATLAB also solve the shared fixture and several random cases with this original expanded G,c in quadprog, using no additional separate bounds if they are already included in G. Compare its action and full objective to the consolidated numerical QP and analytical QP. This tests the equivalence rather than introducing a new solver.

## 5. Independent regression fixture (no A dependency)

Run this fixture locally before integration, exactly. It is the v2 interface with the latest pure-QP expectations. Use a local helper inside test_C unless A's reference_case is already present and matches it; do not create/modify A's shared fixture.

~~~matlab
cfg = struct('M',1,'N',2,'K',3,'T',1,'dt_s',0.1, ...
   'Pmin_W',5,'Pmax_W',30,'Ptot_W',40,'sMin',[.15;.20], ...
   'dp_W',12,'ds',.35,'rho',0,'tol',1e-8,'enableMILP',false);
U_prop = [1 .2 .4; .2 .2 .8; .8 .5 .4; .2 .3 .6];
w = [.40;.35;.25];
u_prev = [.60;.40;.55;.45];
L = [0;0;.15;.20]; U = ones(4,1); delta = [.48;.48;.35;.35];
cfg.con.lb = [.12;0;.20;.20];
cfg.con.ub = [1;.88;.90;.80];
cfg.con.Aineq = [1 1 0 0;0 0 1 1];
cfg.con.bineq = [1.2;1];
~~~

Expected normalized action, by either QP implementation:

    [0.57; 0.35; 0.595; 0.335]
    full J = 0.25135

Here b is already feasible. Expected physical action for A's conversion (illustration only; C returns normalized x): [19.25 W;13.75 W;0.595;0.335]. Budget and box multipliers may all be zero. Do NOT use the old rho=0.2 fixture action [0.575;43/120;0.5875;17/48] or old cost 0.254458333...; those belong to the excluded extended model.

## 6. Required tests and actual MATLAB cross-validation

Create a self-contained zero-argument test_C function. Add only its own qp and tests paths, relative to its location, so it can run even if the integrator is incomplete. Use assertions, report failing cases and keep evidence. The MATLAB solver and analytical solver must be verified independently. Do not substitute the previously run Python result for the MATLAB tests.

### 6.1 Deterministic hand-checkable fixtures

Use projection helper directly for the generic blocks below. To test full solvers with these or equivalent targets, embed a block in a valid power/share cell layout, use valid normalized proposals (e.g. repeated identical proposals equal to b), and choose the other block feasible. Use original constraints and KKT residuals where appropriate.

| Case | b | l | r | B | Expected x |
|---|---|---|---|---:|---|
| Active budget | [.65,.50] | [0,0] | [1,1] | 1 | [.575,.425] |
| Budget plus lower bound | [.65,.50] | [.60,0] | [1,1] | 1 | [.60,.40] |
| Upper only; budget slack | [.90,.20] | [0,0] | [.70,1] | 1 | [.70,.20] |
| Flat multiplier interval | [1,.30] | [0,.20] | [.60,1] | .80 | [.60,.20] |
| Budget and upper bound | [.95,.80,.60] | [0,.10,.10] | [.20,1,1] | 1 | [.20,.50,.30] |
| Fixed coordinate (zero slew) | [.90,.70] | [.40,0] | [.40,.80] | 1 | [.40,.60] |
| Tied bound sources | [.10,.90] | [.20,.40] | [.60,.80] | 1 | [.20,.80] |

For the flat interval, any theta from 0.1 to 0.4 is valid; do not require a specific multiplier. For active-budget example theta=.075, actual pure-QP lambda=.15, original-scale mu=nu=0. For budget-plus-lower-bound case theta=.10, lambda=.20, mu1=.10, remaining bound multipliers zero. For tied bound sources use L=[.2;0], U=[1;.8], v=[.4;.6], delta=[.2;.2]; verify the lifted certificate.

Also test:
- Shared fixture (exact action and full cost, both solvers).
- Equality of projected unweighted average and pure QP at uniform positive weights (and no smoothing).
- A legacy nonzero cfg.rho does not affect pure QP action or objective.
- Slack/equality-at-zero-multiplier budget cases; multiple blocks in preserved cell-major order.
- Valid nonfeasible proposals; ensure they are not simply returned or clipped independently when joint budgets bind.

### 6.2 Random multicell verification

Use a documented local or explicitly controlled seed (e.g. 20261223). Run at least 80 feasible randomly generated one-cell and three-cell cases with 2 or 3 slices and different K/weights. Generate a valid previous action and effective bounds from explicit L,U,v,delta similarly to A; avoid generating infeasible test inputs accidentally. Include binding budgets and bound constraints, not just unconstrained weighted means. Use common inputs for both solvers. Check:
- sol.exitflag==1, sol.feasible, admission=[] and normalized shapes.
- Each solver's independent full J (constant restored).
- KKT primal, dual, stationarity and complementary slackness, including original lifted certificate on test cases with explicit original bounds.
- Maximum coordinate error norm(xqp-xkkt,inf) and absolute full objective difference. Suggested acceptance tolerances 1e-6 for action/full-objective comparison and 1e-8 for KKT residuals, with actual measured values reported. Do not loosen thresholds silently. Investigate numerical exceptions and record failures.
- On a reproducible subset (at least 10), also cross-check expanded original-inequality quadprog formulation.
- Time solver and analytical method on same machine. Report min/median/p95/p99 and max or median/max with sample counts if sample size too small; do not confuse solver-only time with end-to-end RIC execution. No requirement to assert an arbitrary speedup.

### 6.3 Failure and contract tests

Verify invalid shapes, nonfinite proposals/weights/bounds, out-of-range normalized proposals, invalid weights (zero/negative or not summing to one), invalid budget row partitions (overlapping or missing coordinates/nonbinary row coefficients), inconsistent bounds, and infeasible sum of lower bounds. Cover solver failure behavior and never report fallback as success. Validate the return fields and full objective including constant. No unexpected dependence on LP/MILP/radio/cfg.rho. Keep tests able to exercise standalone project_blocks and analytical solver when numerical reference is unavailable, but **report the MATLAB cross-check as incomplete** in that situation.

## 7. Handoff, output and definition of done

From the MATLAB project root, the public test entry point must be runnable using:

~~~matlab
addpath('qp','tests')
test_C
~~~

If you provide a separate evidence runner, document its exact command; a fresh MATLAB session must be able to reproduce the evidence. Include a small table/CSV or MAT with per-case actions or errors, objective differences, all residuals, timing, status, seed/test-case ID and version. Save a readable comparison figure (e.g. action differences and max KKT residuals across cases), with correct units and no fabricated results. Save actual test logs and a concise `../knowledge_base/reports/C.md` covering:
- exact chosen scope PURE QP, model and source of analytical derivation;
- public function signatures, required inputs/outputs, failure semantics and dependency requirements;
- actual MATLAB version, numerical options and seed, counts, tolerances, measured maxima and all failures;
- verification of original vs consolidated constraints/certificates;
- limitation that this is solver correctness, not wireless performance;
- AI-assisted consolidation attribution and final handoff to Member A.

Previous independent mathematical verification evidence (if available) is in the companion MD and the saved Python script/JSON; preserve it, and add actual MATLAB evidence separately. Do not describe the prior 88 Python cases as MATLAB tests. If MATLAB/Optimization Toolbox is inaccessible (a prior launch returned MathWorks error 5202), stop claiming cross-validation successful: implement and self-check what is possible, log the specific blocker, provide exact commands for local execution, and clearly list the unfinished validation.

**Completion criteria:** all three public functions implemented in MATLAB; documented compatible v2 API; analytical routine independent of quadprog; correct pure objective and derivatives; original-scale KKT multipliers; exact compact/original constraint equivalence demonstrated; standalone tests run successfully with verified results and no hidden mock data; Member A can call both solvers and projection without any other dependencies. No work from A, B or D is required to finish Member C.

Handoff summary to A must state that the old extended-QP example is superseded by x=[.57;.35;.595;.335] and J=.25135. Keep `project_blocks` public for both baselines. Do not modify A's stale integration assertion; inform A to update it when integrating. Stop when C is complete.
