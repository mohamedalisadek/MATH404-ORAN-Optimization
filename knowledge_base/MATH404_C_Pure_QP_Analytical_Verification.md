# Member C — Pure QP: original KKT derivation, consolidated KKT, and independent verification

**MATH404 | Open RAN Black-Box Conflict Arbiter | 23 December 2026**

## Scope and authorship disclosure

This document covers the **pure weighted quadratic disagreement model** in full; the LP is introduced only to explain the alternative loss and comparison design. The smoothing/movement penalty (extended QP) is excluded from the current phase. The hard slew-rate constraints remain. The optional MILP is outside this document.

**AI-assisted contribution:** ChatGPT suggested applying exact constraint consolidation (intersection of static and slew-rate bounds) to this project, reducing the one-cell/two-slice KKT bookkeeping from 18 scalar multipliers to 10. ChatGPT also drafted both derivations and wrote and ran the independent verification harness accompanying this document. These are standard optimization techniques, not new methods invented by AI or by the student. Mohammed Ali should review and reproduce the mathematics independently; this document does not assert that the drafted proof or consolidation was his unaided work.

The original five-constraint approach is valid and is presented FIRST for direct pen-and-paper study. Consolidation is a mathematically equivalent convenience, not required for the numerical QP, not an approximation, and not a claim of new optimization theory. The purpose is to verify the numerical QP using an independently derived specialized solver.

## 1. From the problem definition to the complete optimization formulation

This section is the learning path used in the discussion: first understand why an objective is needed, then derive the LP and QP candidates, obtain the unconstrained pure-QP solution, introduce the five physical constraints, and only then move to the KKT system.

### 1.1 Engineering problem: competing black-box xApps

Suppose a single 5G base station receives three simultaneous requests for the same transmit-power control:

| xApp | Proposal (illustrative) |
|---|---:|
| Throughput xApp | 30 W |
| Energy xApp | 10 W |
| Fairness xApp | 20 W |

One actuator cannot execute all three values simultaneously. Each xApp may pursue a different private objective, but the arbiter cannot inspect that vendor-specific objective. What it observes is the proposals, operator priorities, previous **executed** action, and allowed resource constraints. It must return a single feasible action.

The engineering question is therefore: **how do we choose one feasible decision that minimizes disagreement with competing proposals?** The arbiter does not directly optimize throughput, energy or fairness; those outcomes are evaluated independently by the wireless model (Member D). Agreement with proposals is a measurable proxy, not a guarantee of network performance.

### 1.2 Start with a scalar decision and invent a disagreement measure

For the illustrative scalar problem, define the decision $x\in\mathbb R$ and the proposal $a_k$ from xApp k. The residual of that app is

$$
e_k=x-a_k.
$$

For $x=25$ W and proposals (30,10,20) W, the residuals are (-5,15,5) W.

A naive objective $\sum_k e_k$ is unsuitable: signed deviations can cancel, the quantity can be negative, and minimizing it tends to favor smaller x instead of minimizing disagreement. We want each individual disagreement to contribute a nonnegative amount.

Two natural modeling choices are

$$
|e_k|=|x-a_k|,\qquad e_k^2=(x-a_k)^2.
$$

For the above example, total absolute disagreement is 25 W and total squared disagreement is 275 W². The square penalizes larger errors more strongly relative to smaller errors. It is differentiable, while the absolute value has a kink at zero. Neither is derived from a physical RAN law; both are modeling choices worth comparing experimentally.

Introduce operator priorities $w_k>0$, normalized so $\sum_k w_k=1$. The scalar models are

$$
J_1(x)=\sum_{k=1}^K w_k|x-a_k|,\qquad
J_2(x)=\sum_{k=1}^K w_k(x-a_k)^2.
$$

A higher weight makes deviation from that proposal cost more in the chosen loss. Normalizing the weights is a convention: multiplying all positive weights by the same positive constant does not change the minimizer.

### 1.3 Generalize to multiple cells, slices and controls

Now define M as the number of cells, N as the number of slices per cell, q=MN, d=2q, and K as the number of xApps. Let the physical resource decision be

$$
u=\begin{bmatrix}p_{11}&\cdots&p_{MN}&s_{11}&\cdots&s_{MN}\end{bmatrix}^T.
$$

Powers are in watts; shares are fractional (e.g., 0.40 represents 40%). For one cell and two slices, $u=[p_1,p_2,s_1,s_2]^T$. The order is always all powers first, then all shares, with cell-major ordering within each half. Comparing watts and a dimensionless fraction using the same unscaled numerical distance would impose an arbitrary relative importance caused by units, so use range normalization:

$$
x^p_{mn}=\frac{p_{mn}-P_{\min}}{P_{\max}-P_{\min}},\qquad x^s_{mn}=s_{mn}.
$$

The inverse map is $p_{mn}=P_{\min}+(P_{\max}-P_{\min})x^p_{mn}$ and $s_{mn}=x^s_{mn}$. The normalized action $x\in\mathbb R^d$ and every proposal $a_k\in\mathbb R^d$ use the same layout. Proposal vectors form the columns of $U_{\rm prop}\in\mathbb R^{d\times K}$, and $w\in\mathbb R^K$.

Range normalization makes the variables dimensionless; it still assumes equal importance per normalized coordinate and does not claim equal effects on wireless performance. This is an explicit modeling limitation. A later study might investigate parameter-specific scales; that is outside the current course phase.

The two vector losses become

$$
\boxed{J_{\rm LP}(x)=\sum_kw_k\|x-a_k\|_1
=\sum_kw_k\sum_{j=1}^d|x_j-a_{jk}|}
$$

$$
\boxed{J_{\rm QP}(x)=\sum_kw_k\|x-a_k\|_2^2
=\sum_kw_k\sum_{j=1}^d(x_j-a_{jk})^2.}
$$

Here $a_{jk}$ is proposal k's coordinate j. Both will use the same feasible set, denoted $\mathcal U_t$, defined below. They differ ONLY in the disagreement measure in this comparison. The extended-QP smoothing penalty is excluded; retain the hard change limits identically for both.

### 1.4 Why the first becomes LP and the second QP

The L1 objective is piecewise linear but is not directly a linear expression in x due to the absolute value. Introduce an auxiliary nonnegative variable $e_{jk}$ for each residual, with

$$
e_{jk}\ge x_j-a_{jk},\qquad e_{jk}\ge a_{jk}-x_j.
$$

Then $e_{jk}\ge |x_j-a_{jk}|$. Because each $w_k$ is strictly positive and each e variable has no other purpose, at any optimum $e_{jk}=|x_j-a_{jk}|$: otherwise reducing it to the absolute residual strictly decreases the cost without violating a constraint. Consequently,

$$
\min_{x\in\mathcal U_t,e\ge0}\sum_{k,j}w_ke_{jk}
\quad\text{s.t.}\quad -e_{jk}\le x_j-a_{jk}\le e_{jk}
$$

is an exact LP once the common linear constraints are imposed. This contextual derivation explains the LP baseline; detailed robustness and LP verification belong to Member B.

The squared objective already has linear and quadratic terms after expansion. We will derive that QP explicitly. We do not include the smoothing penalty, MILP admission or additional QoS constraints in this derivation.

### 1.5 Derive the QP objective and standard form by hand

From here, write J for the pure QP objective. Use the definition of the squared Euclidean norm:

$$
\begin{aligned}
J(x)&=\sum_k w_k(x-a_k)^T(x-a_k)\\
&=\sum_k w_k(x^Tx-x^Ta_k-a_k^Tx+a_k^Ta_k)\\
&=\sum_k w_k(x^Tx-2a_k^Tx+a_k^Ta_k).
\end{aligned}
$$

The middle products are identical scalars, so $x^Ta_k=a_k^Tx$. Distribute the sums, and use $\sum_k w_k=1$:

$$
\begin{aligned}
J(x)&=x^Tx\underbrace{\sum_kw_k}_{=1}
-2\left(\sum_kw_ka_k\right)^Tx+\sum_kw_ka_k^Ta_k\\
&=x^Tx-2b^Tx+c,\\
b&:=\sum_k w_ka_k=U_{\rm prop}w,\qquad
c:=\sum_k w_ka_k^Ta_k.
\end{aligned}
$$

The symbol := indicates a definition: b is defined as the weighted mean of the proposals and c is a constant independent of x. At this point we have NOT assumed that b is the optimal solution.

Recall the standard general QP objective

$$
\min_x \frac12x^THx+f^Tx.
$$

This is a mathematical template, not a different engineering objective. The factor one-half is a convenient convention: differentiating $(1/2)x^THx$ with symmetric H produces Hx. As $x^Tx=x^TI_dx$, match the quadratic and linear coefficients of our objective:

$$
\boxed{H=2I_d,\qquad f=-2b=-2\sum_kw_ka_k.}
$$

The additive constant c has no effect on the argmin, but restore it before reporting the full objective. The MATLAB quadprog convention is the standard one-half form.

### 1.6 Unconstrained solution, gradient, Hessian and convexity

Before imposing the constraints, obtain the solution in closed form:

$$
\nabla J(x)=2x-2b,
\qquad\nabla^2J(x)=2I_d.
$$

To find the stationary point, set the gradient equal to zero:

$$
2(x-b)=0\quad\Longrightarrow\quad
\boxed{x_{\rm unc}^*=b=\sum_kw_ka_k.}
$$

The Hessian is positive definite because for any nonzero z,

$$
z^T(2I_d)z=2\|z\|_2^2>0.
$$

Therefore J is strictly convex, so the stationary point is the unique global minimum of the unconstrained problem. This is the **first mathematical closed-form result**, and it follows from derivation rather than assuming that weighted averaging is optimal.

### 1.7 Worked two-dimensional pen-and-paper exercise

The exercise completed in the discussion was

$$
a_1=\begin{bmatrix}0.8\\0.2\end{bmatrix},\quad
a_2=\begin{bmatrix}0.4\\0.6\end{bmatrix},\quad
w_1=0.6,\quad w_2=0.4,\quad x=\begin{bmatrix}x_1\\x_2\end{bmatrix}.
$$

1. Original objective:

$$
J(x)=0.6[(x_1-0.8)^2+(x_2-0.2)^2]
+0.4[(x_1-0.4)^2+(x_2-0.6)^2].
$$

2. Expand and collect terms:

$$
J(x)=x_1^2+x_2^2-1.28x_1-0.72x_2+0.616.
$$

3. Weighted mean by definition:

$$
b=0.6a_1+0.4a_2
=\begin{bmatrix}0.48\\0.12\end{bmatrix}
+\begin{bmatrix}0.16\\0.24\end{bmatrix}
=\begin{bmatrix}0.64\\0.36\end{bmatrix}.
$$

4. Hessian and linear coefficients:

$$
H=\begin{bmatrix}2&0\\0&2\end{bmatrix},
\qquad f=\begin{bmatrix}-1.28\\-0.72\end{bmatrix}.
$$

5. Gradient and stationary point:

$$
\nabla J(x)=\begin{bmatrix}2x_1-1.28\\2x_2-0.72\end{bmatrix}=0
\quad\Longrightarrow\quad
x_{\rm unc}^*=\begin{bmatrix}0.64\\0.36\end{bmatrix}.
$$

Both eigenvalues of H equal two, which verifies strict convexity. The full objective at the minimizer is $0.616-(0.64^2+0.36^2)=0.0768$.

### 1.8 What the projection equivalence actually tells us

Completing the square is a useful additional mathematical insight; it is NOT necessary to solve the original QP, and the unconstrained QP is already convex. Add and subtract $b^Tb$:

$$
\begin{aligned}
J(x)&=x^Tx-2b^Tx+b^Tb-b^Tb+c\\
&=\|x-b\|_2^2+c-b^Tb.
\end{aligned}
$$

Since the last two terms are independent of x and

$$
c-b^Tb=\sum_k w_k\|a_k-b\|_2^2,
$$

we have the identity

$$
\boxed{J(x)=
\underbrace{\sum_kw_k\|a_k-b\|_2^2}_{\text{intrinsic disagreement}}
+\underbrace{\|x-b\|_2^2}_{\text{deviation from weighted consensus}}.}
$$

This makes the structure interpretable:

- First compute b, the ideal compromise with no constraints.
- If b is feasible, no additional adjustment is needed; x*=b.
- Otherwise the constrained optimizer is the feasible action closest to b in Euclidean distance.
- The intrinsic disagreement is the lowest achievable weighted squared cost with no constraints. At the constrained optimum, the additional squared distance is the cost of enforcing feasibility. A high total objective may reflect intrinsic xApp disagreement rather than a bad solver.

For example, normalized shares $b=(0.65,0.50)^T$ require 115% of the resource budget. Taking b directly is infeasible under a unit share budget. Note that if every full proposal is already feasible for the same convex set, their weighted mean is feasible too; the project permits proposals to violate aggregate budgets or movement limits.

For derivation we can keep the original objective (gradient $2(x-b)$), or minimize half of the squared distance (gradient $x-b$). They have the same primal optimum, but their Lagrange multipliers scale differently. Computing b once is possible in either formulation. The main advantage here is interpretation and recognition of separability, not a dramatic simplification of the gradient. Later sections derive the KKT solution directly from the ORIGINAL objective.

### 1.9 Introduce the five physical constraint groups

We have the desired unconstrained decision; now impose feasibility. Let $u^{\rm prev}$ be the previous executed physical action and v its normalized version. The physical constraints per cell are:

| Group | Physical inequality | Why it is needed |
|---|---|---|
| C1 | $P_{\min}\le p_{mn}\le P_{\max}$ | Per-slice power range; active-slice assumption |
| C2 | $\sum_n p_{mn}\le P_{\rm tot}$ | Shared power budget in each cell |
| C3 | $\sum_n s_{mn}\le1$ | Shared PRB budget; unused resources remain allowed |
| C4 | $s_{\min,n}\le s_{mn}\le1$ | Guaranteed minimum share and valid fractional range |
| C5 | $|p_{mn}-p^{\rm prev}_{mn}|\le\Delta_p$, $|s_{mn}-s^{\rm prev}_{mn}|\le\Delta_s$ | Hard per-step movement limits relative to the actual executed action |

The joint budgets use inequalities, not equalities. This is deliberate: a cell need not allocate all available power or PRBs. Hard slew limits are **not** an objective penalty; they are retained in the pure-QP model.

### 1.10 Convert every constraint to normalized linear form

Let $P_{\rm range}=P_{\max}-P_{\min}>0$ and use $p=P_{\min}+P_{\rm range}x^p$.

**C1:** $P_{\min}\le P_{\min}+P_{\rm range}x^p\le P_{\max}$, hence $0\le x^p\le1$.

**C2:**

$$
\begin{aligned}
\sum_n(P_{\min}+P_{\rm range}x^p_{mn})&\le P_{\rm tot}\\
NP_{\min}+P_{\rm range}\sum_nx^p_{mn}&\le P_{\rm tot}\\
\boxed{\sum_nx^p_{mn}\le B_p:=\frac{P_{\rm tot}-NP_{\min}}{P_{\rm range}}.}
\end{aligned}
$$

**C3:** Since share variables are unchanged, $\sum_nx^s_{mn}\le1$.

**C4:** Similarly, $s_{\min,n}\le x^s_{mn}\le1$.

**C5:** Expand the absolute value into two inequalities. For power,

$$
|p-p^{\rm prev}|=P_{\rm range}|x^p-v^p|\le\Delta_p
\quad\Longrightarrow\quad
v^p-\delta_p\le x^p\le v^p+\delta_p,
\qquad\delta_p=\frac{\Delta_p}{P_{\rm range}}.
$$

For shares, $v^s-\delta_s\le x^s\le v^s+\delta_s$, with $\delta_s=\Delta_s$. In full-vector form $v-\delta\le x\le v+\delta$.

The feasible set $\mathcal U_t$ is the intersection of all five groups. Because they are linear inequalities, it is convex and closed. Because C1 and C4 bound all variables, it is bounded. If the physical budgets, floors and bounds are constant and v was feasible, choosing x=v satisfies them and every nonnegative movement limit (zero movement). Thus v witnesses nonemptiness at the next interval. Strict convexity and nonempty compact feasibility imply a unique constrained minimizer.

### 1.11 The project fixture: derive the actual constraints before KKT

For M=1, N=2, take the illustrative agreed settings

$$
P_{\min}=5\,{\rm W},\quad P_{\max}=30\,{\rm W},\quad P_{\rm tot}=40\,{\rm W},
\quad s_{\min}=(0.15,0.20),
\quad\Delta_p=12\,{\rm W},\quad\Delta_s=0.35.
$$

The previous executed physical action is $(20,15,0.55,0.45)^T$. Its normalized version is

$$
v=\begin{bmatrix}(20-5)/25\\(15-5)/25\\0.55\\0.45\end{bmatrix}
=\begin{bmatrix}0.60\\0.40\\0.55\\0.45\end{bmatrix}.
$$

The power step is 12/25=0.48, the share step is 0.35, and the normalized power cap is (40-2*5)/25=1.2. Write the static bounds and step vector:

$$
L=(0,0,0.15,0.20)^T,\quad U=(1,1,1,1)^T,
\quad\delta=(0.48,0.48,0.35,0.35)^T.
$$

The original formulation retains both the static bounds $L\le x\le U$ and the slew bounds $v-\delta\le x\le v+\delta$, plus the two budget inequalities. The budgets form

$$
A=\begin{bmatrix}1&1&0&0\\0&0&1&1\end{bmatrix},\quad
h=\begin{bmatrix}1.2\\1\end{bmatrix}.
$$

For reference, the exact intersection gives the effective bounds $l=\max(L,v-\delta)$ and $r=\min(U,v+\delta)$ elementwise:

$$
l=(0.12,0,0.20,0.20)^T,\qquad r=(1,0.88,0.90,0.80)^T.
$$

The original five-group formulation is

$$
\boxed{\begin{aligned}
\min_x\quad&\tfrac12x^T Hx+f^Tx\\
\text{s.t.}\quad & Ax\le h,\\
& L\le x\le U,\\
& v-\delta\le x\le v+\delta.
\end{aligned}}
$$

The alternative consolidated formulation is the same objective with $Ax\le h$ and $l\le x\le r$ only. **AI-assisted suggestion:** ChatGPT suggested this exact bounds consolidation for our project; its equivalence and the relationship between the two sets of KKT multipliers are explicitly derived in Section 3. We will nevertheless begin KKT with the original five groups.

At this stage, the QP formulation is complete and can already be sent to a standard numerical solver. KKT is not needed merely to call quadprog. The project requires KKT because Member C must independently derive and verify a specialized solution, not only use an existing solver.

### 1.12 KKT refresher before applying it to the project

Start with the scalar convex example $\min_x f(x)=(x-3)^2$, subject to $x\le2$. Without constraints, $f'(x)=2(x-3)=0$ gives x=3. With the constraint, x=3 is infeasible and the optimum is x=2, despite $f'(2)=-2\ne0$. The objective derivative alone no longer determines the optimum.

Write $g(x)=x-2\le0$ and construct

$$
\mathcal L=(x-3)^2+\lambda(x-2).
$$

The four conditions are stationarity $2(x-3)+\lambda=0$; primal feasibility $x-2\le0$; dual feasibility $\lambda\ge0$; and complementary slackness $\lambda(x-2)=0$.

Try $\lambda=0$: stationarity gives x=3, violating feasibility, so reject it. If $\lambda>0$, complementary slackness gives x=2. Substitution yields $\lambda=2$. Both primal and dual conditions hold, so the convex problem has its unique optimum at x=2. If the constraint were instead $x\le4$, x=3 and $\lambda=0$ would satisfy all four conditions.

We do not need to prove the general KKT theorem from scratch. We need to construct the Lagrangian, derive the conditions for THIS problem, construct a valid solution/certificate, and demonstrate global optimality and agreement with an independent solver. That is the analytical verification requirement of Member C.
## 2. Approach A — retain the five original constraint groups

All constraints below are in the normalized domain. Define $B_p=(P_{\rm tot}-NP_{\min})/(P_{\max}-P_{\min})$, $\delta_p=\Delta_p/(P_{\max}-P_{\min})$, $\delta_s=\Delta_s$. Let $i=(m-1)N+n$ be a power index in $1,\dots,q$ and let the corresponding share have full-vector index $q+i$. Write $x^p_i=x_i$, $x^s_i=x_{q+i}$.

| Group | Original inequalities, in normalized form | Nonnegative multipliers |
|---|---|---|
| C1 | $-x^p_{mn}\le0$, $x^p_{mn}-1\le0$ | $\alpha^-_{mn},\alpha^+_{mn}$ |
| C2 | $\sum_n x^p_{mn}-B_p\le0$ | $\lambda^p_m$ |
| C3 | $\sum_n x^s_{mn}-1\le0$ | $\lambda^s_m$ |
| C4 | $s_{\min,n}-x^s_{mn}\le0$, $x^s_{mn}-1\le0$ | $\beta^-_{mn},\beta^+_{mn}$ |
| C5 | $v_j-\delta_j-x_j\le0$, $x_j-v_j-\delta_j\le0$ for every $j=1,\ldots,d$ | $\gamma^-_j,\gamma^+_j$ |

Five groups are not five scalar inequalities. C1 and C4 each have two inequalities per slice, C5 has two per decision coordinate, and C2/C3 each have one per cell. In total, this formulation has $4d+2M$ scalar multipliers. For M=1 and N=2 (d=4), this gives **18 multipliers**. It is manageable, but it creates more algebraic bookkeeping because several bounds can be redundant.

### 2.1 Full Lagrangian (no consolidation)

$$
\begin{aligned}
\mathcal L_o={}&J(x)\\
&+\sum_{m,n}\Big[\alpha^-_{mn}(-x^p_{mn})
+\alpha^+_{mn}(x^p_{mn}-1)\Big]\\
&+\sum_m\lambda^p_m\Big(\sum_n x^p_{mn}-B_p\Big)\\
&+\sum_m\lambda^s_m\Big(\sum_n x^s_{mn}-1\Big)\\
&+\sum_{m,n}\Big[\beta^-_{mn}(s_{\min,n}-x^s_{mn})
+\beta^+_{mn}(x^s_{mn}-1)\Big]\\
&+\sum_{j=1}^d\Big[\gamma^-_j(v_j-\delta_j-x_j)
+\gamma^+_j(x_j-v_j-\delta_j)\Big].
\end{aligned}
$$

### 2.2 Original KKT conditions

**Stationarity.** Differentiate with respect to each of the d coordinates, using $i=(m-1)N+n$.

Power:

$$
2(x^p_{mn}-b^p_{mn})+\lambda^p_m-\alpha^-_{mn}
+\alpha^+_{mn}-\gamma^-_i+\gamma^+_i=0.
$$

PRB share:

$$
2(x^s_{mn}-b^s_{mn})+\lambda^s_m-\beta^-_{mn}
+\beta^+_{mn}-\gamma^-_{q+i}+\gamma^+_{q+i}=0.
$$

**Primal feasibility.** All C1–C5 inequalities in the table hold.

**Dual feasibility.** Every multiplier of every original scalar inequality is nonnegative.

**Complementary slackness.** For each indexed constraint:

$$
\begin{aligned}
\alpha^-_{mn}(-x^p_{mn})&=0,&
\alpha^+_{mn}(x^p_{mn}-1)&=0,\\
\lambda^p_m(\sum_n x^p_{mn}-B_p)&=0, &
\lambda^s_m(\sum_n x^s_{mn}-1)&=0,\\
\beta^-_{mn}(s_{\min,n}-x^s_{mn})&=0,&
\beta^+_{mn}(x^s_{mn}-1)&=0,\\
\gamma^-_j(v_j-\delta_j-x_j)&=0,&
\gamma^+_j(x_j-v_j-\delta_j)&=0.
\end{aligned}
$$

A strictly slack constraint has zero multiplier. An active constraint can have a positive OR zero multiplier; activity alone does not determine its multiplier. When constraints coincide there can be multiple dual solutions. The primal optimum remains unique.

### 2.3 How to use the original KKT system

A traditional pen-and-paper solution picks plausible active inequalities, sets the others' multipliers to zero, treats the active inequalities as equalities, solves stationarity and then checks primal/dual feasibility. The first candidate satisfying all four conditions is the global optimum. The difficulty is not that 18 multipliers are intrinsically unsolvable; it is that many combinations and redundant bounds must be tracked when multiple cells and slices are introduced. Section 3 simplifies exactly this bookkeeping.

## 3. Approach B — consolidation (AI-assisted suggestion for this project)

Define static normalized lower and upper vectors $L=[0_q;s_{\min}({\rm repeated~over~cells})]$ and $U=\mathbf1_d$. C1/C4 give $L\le x\le U$, and C5 gives $v-\delta\le x\le v+\delta$. At each coordinate their intersection is exactly

$$
l_j=\max(L_j,v_j-\delta_j),\qquad
r_j=\min(U_j,v_j+\delta_j).
$$

Proof of equivalence: $x_j\ge l_j$ if and only if $x_j\ge L_j$ AND $x_j\ge v_j-\delta_j$. Similarly $x_j\le r_j$ if and only if both original upper inequalities hold. No feasible point is added or lost. Keep C2/C3 unchanged through $Ax\le h$, where A has one row per power/share block; each row has ones in its block and zeros elsewhere, and $h=[B_p\mathbf1_M;\mathbf1_M]$.

The complete compact QP is

$$
\min_x\;\frac12x^T(2I_d)x-2b^Tx
\quad\text{s.t.}\quad Ax\le h,\quad l\le x\le r.
$$

It has $2d+2M$ scalar multipliers, or **10** in the one-cell/two-slice example, instead of 18.

### 3.1 Consolidated Lagrangian and KKT

Using budget, effective-lower and effective-upper multipliers $\lambda,\mu,\nu$:

$$
\boxed{\mathcal L_c=J(x)+\lambda^T(Ax-h)+\mu^T(l-x)+\nu^T(x-r).}
$$

The four conditions:

$$
\begin{aligned}
&2(x-b)+A^T\lambda-\mu+\nu=0 &&\text{(stationarity)}\\
&Ax\le h,\quad l\le x\le r &&\text{(primal feasibility)}\\
&\lambda,\mu,\nu\ge0 &&\text{(dual feasibility)}\\
&\lambda_m(Ax-h)_m=0,\quad\mu_j(l_j-x_j)=0,\quad
\nu_j(x_j-r_j)=0 &&\text{(complementary slackness)}.
\end{aligned}
$$

Here the budget index m runs over all 2M rows, not just the M cells.

### 3.2 Equivalence of the KKT certificates (not just the feasible sets)

For every coordinate, aggregate its original static lower multiplier (alpha or beta) and original lower slew multiplier:

$$
\mu_j=\sigma^-_j+\gamma^-_j,\qquad
\nu_j=\sigma^+_j+\gamma^+_j,
$$

where sigma denotes the corresponding alpha/ beta static multipliers. If a bound is the weaker of two, it can carry no positive multiplier at a feasible point: whenever it is strictly slack, complementary slackness forces zero. Thus aggregation preserves stationarity and complementary slackness for the effective bound. Budget multipliers do not change.

Conversely, to recover a **valid original five-group KKT certificate** from the compact certificate, assign all of each effective bound multiplier to whichever original bound determines the effective value. More concretely:

- If $L_j\ge v_j-\delta_j$, set $\sigma^-_j=\mu_j,\gamma^-_j=0$; otherwise set $\sigma^-_j=0,\gamma^-_j=\mu_j$.
- If $U_j\le v_j+\delta_j$, set $\sigma^+_j=\nu_j,\gamma^+_j=0$; otherwise set $\sigma^+_j=0,\gamma^+_j=\nu_j$.
- If the static and slew bounds are equal, any nonnegative split summing to the effective multiplier works; assigning to the static one is a deterministic choice.

This lift preserves the stationarity terms exactly. A positive lifted multiplier multiplies an original constraint that is active, so complementary slackness also holds; all multipliers remain nonnegative, and feasible sets are equal. Hence the two KKT systems certify the same unique primal decision. Dual values themselves need not be unique.

## 4. Derive the specialized analytical solution

The objective $J(x)=\sum_j(x_j-b_j)^2+(c-b^Tb)$ is coordinate-separable, and the budgets are independent: each coordinate belongs to exactly one power or share budget block. Thus there are 2M independent N-dimensional minimizations. This is exact for the CURRENT constraints, not for a future coupled power-spectral-density, throughput or interference constraint.

For one block, write z for the decision, b for its corresponding weighted-average subvector, and B for its normalized budget:

$$
\min_z\;\sum_i(z_i-b_i)^2\quad
\text{s.t.}\quad l_i\le z_i\le r_i,\quad\sum_i z_i\le B.
$$

We retain the scale of the original objective. The stationarity equation is

$$
2(z_i-b_i)+\lambda-\mu_i+\nu_i=0.
$$

Define $\theta:=\lambda/2$, and consider the three possibilities for a fixed budget multiplier:

- Interior coordinate: $l_i<z_i<r_i$. Both bound multipliers vanish; $z_i=b_i-\theta$.
- Lower bound active: $z_i=l_i<r_i$. Upper multiplier vanishes, lower multiplier is $2(l_i-b_i+\theta)\ge0$, so $b_i-\theta\le l_i$.
- Upper bound active: $z_i=r_i>l_i$. Lower multiplier vanishes, upper multiplier is $2(b_i-\theta-r_i)\ge0$, so $b_i-\theta\ge r_i$.

All cases, including a fixed coordinate $l_i=r_i$, are handled by the unified formula

$$
\boxed{z_i(\theta)=\min\{r_i,\max\{l_i,b_i-\theta\}\}.}
$$

Recover the original-objective multipliers with

$$
\boxed{\lambda=2\theta,\quad
\mu_i=2[l_i-(b_i-\theta)]_+,\quad
\nu_i=2[(b_i-\theta)-r_i]_+.}
$$

Here $[a]_+=\max(a,0)$. Inspect the three cases to see that these values satisfy stationarity and the two box complementarity equations, including fixed-coordinate bounds. **Do not confuse the physical KKT multiplier $\lambda$ with the shifted-projection multiplier $\theta$:** the factor of two is required for $J(x)=\sum_k w_k\|x-a_k\|^2$. A half-squared-distance projection objective would instead have $\theta$ as its budget multiplier.

### 4.1 Solve for the budget multiplier

Check feasibility first: every $l_i\le r_i$ and $\sum_i l_i\le B$. These conditions are sufficient for a block because choosing l already satisfies the upper limits and the budget.

Evaluate $z(0)=\operatorname{clip}(b,l,r)$.

1. If $\sum_i z_i(0)\le B$, choose $\theta=0$. The budget can be slack or exactly binding with a zero multiplier.
2. If $\sum_i z_i(0)>B$, the budget must bind and $\theta>0$. Find a root of

$$
g(\theta)=\sum_i\operatorname{clip}(b_i-\theta,l_i,r_i)-B=0.
$$

Each summand is continuous, piecewise linear and non-increasing in theta; hence g is also continuous and non-increasing. At $\theta=0$ it is positive in case 2. At $\theta_{\rm hi}=\max(0,\max_i(b_i-l_i))$, every clipped coordinate equals its lower bound, so $g(\theta_{\rm hi})\le0$. The intermediate value theorem guarantees at least one root on this interval, even if g has flat portions.

Bisection: maintain $g(\theta_{\rm lo})>0$ and $g(\theta_{\rm hi})\le0$; evaluate the midpoint and replace lo if g is positive, otherwise replace hi. Return the feasible upper endpoint (up to floating-point tolerance). Stop at a declared interval tolerance, and report numerical failure if feasibility or KKT residual checks fail. If g is zero over a flat interval, any point of that interval may be a valid multiplier; compare primal actions, not multiplier values.

Inexact bisection is a numerical algorithm for the analytically derived KKT structure; the result is not an exact finite closed-form expression for lambda in every case.

### 4.2 Why the solution is globally optimal

For any feasible y and a candidate x* satisfying original or consolidated KKT, write the corresponding inequalities as $Gx\le c_G$ and their multipliers as $\eta\ge0$. Stationarity gives $2(x^*-b)=-G^T\eta$. Complementarity gives $\eta^T(Gx^*-c_G)=0$. Expanding J around x*:

$$
\begin{aligned}
J(y)-J(x^*)
&=\|y-x^*\|^2+2(x^*-b)^T(y-x^*)\\
&=\|y-x^*\|^2-\eta^TG(y-x^*)\\
&=\|y-x^*\|^2+\eta^T(c_G-Gy)\\
&\ge\|y-x^*\|^2\ge0.
\end{aligned}
$$

This is an explicit sufficiency proof for our QP: for any different feasible y, the squared norm is strictly positive, proving uniqueness. The clipping/multiplier construction produces such a certificate across all blocks, and the lift in Section 3.2 gives a certificate for the original five groups. No general theorem proof or assumption of strictly feasible interior is needed for this construction (including degenerate boxes).

## 5. Hand calculations (representative cases)

### 5.1 Shared project reference: one cell, two slices, three xApps

$$
U_{\rm prop}=\begin{bmatrix}
1&0.2&0.4\\0.2&0.2&0.8\\0.8&0.5&0.4\\0.2&0.3&0.6
\end{bmatrix},~~w=(0.40,0.35,0.25)^T,~~v=(0.60,0.40,0.55,0.45)^T.
$$

With Pmin=5 W, Pmax=30 W, Ptot=40 W, share floors 0.15 and 0.20, deltaP=12 W and deltaS=0.35, the normalized step vector is $(0.48,0.48,0.35,0.35)^T$.

$$
l=(0.12,0,0.20,0.20)^T,\quad r=(1,0.88,0.90,0.80)^T,\quad
A=\begin{bmatrix}1&1&0&0\\0&0&1&1\end{bmatrix},~~h=(1.2,1)^T.
$$

The weighted mean is $(0.57,0.35,0.595,0.335)^T$. Its power sum is 0.92 < 1.2 and share sum 0.93 < 1; every coordinate is within its effective bounds. Therefore x*=b, all multipliers may be zero, and the full objective is **0.25135**. Physical action is $(19.25\,\text W,13.75\,\text W,0.595,0.335)$.

This is a regression fixture, not by itself a convincing verification of active constraints.

### 5.2 Budget active; no bound active

For $b=(0.65,0.50)$, bounds [0,1], and B=1, the provisional sum is 1.15. In the original five-group stationarity system (other multipliers zero), $2(z_1-0.65)+\lambda=0$, $2(z_2-0.50)+\lambda=0$, and $z_1+z_2=1$. Thus $\lambda=0.15$, $\theta=0.075$ and $z^*=(0.575,0.425)$. All four KKT conditions hold.

### 5.3 Budget and lower bound active together

Set $b=(0.65,0.50)$, $l=(0.60,0)$, $r=(1,1)$, B=1. Without the lower bound the first coordinate would be 0.575, which violates it. Thus $z_1=0.60$, $z_2=0.40$. From stationarity on coordinate 2, $\lambda=2(0.50-0.40)=0.20$, so theta=0.10. Coordinate 1 gives $\mu_1=2(0.60-0.65)+0.20=0.10$. All other box multipliers are zero. Primal feasibility, dual feasibility, stationarity and all complementarity checks hold.

### 5.4 Other deliberate corner cases

| Configuration (b, l, r, B unless otherwise noted) | Analytically expected action |
|---|---|
| Upper bound with slack budget: b=(0.9,0.2), l=(0,0), r=(0.7,1), B=1 | (0.7,0.2), lambda=0 |
| Flat multiplier interval: b=(1,0.3), l=(0,0.2), r=(0.6,1), B=0.8 | (0.6,0.2), every theta in [0.1,0.4] works |
| Binding budget and upper bound: b=(0.95,0.8,0.6), l=(0,0.1,0.1), r=(0.2,1,1), B=1 | (0.2,0.5,0.3), theta=0.3 |
| Fixed coordinate from zero slew: b=(0.9,0.7), l=(0.4,0), r=(0.4,0.8), B=1 | (0.4,0.6), theta=0.1 |
| Tied static and slew bounds: b=(0.1,0.9), L=(0.2,0), U=(1,0.8), v=(0.4,0.6), delta=(0.2,0.2), B=1 | (0.2,0.8), lambda=0 is valid |

## 6. Independent numerical verification — actual execution

The accompanying script is **not** the production MATLAB implementation. It verifies the mathematical derivation in three independent ways:

1. Implements the analytically derived clipping formula and scalar bisection in Python.
2. Builds all original static and slew inequalities SEPARATELY, without consolidation. An independent exhaustive active-face enumeration searches feasible equality-constrained projections on each small block; it never uses the clipping formula, consolidated bounds, or bisection. In a polytope, the optimum lies on a face; enumerating independent active rows of that face includes its affine projection. This oracle is intentionally for small test instances, not a scalable production method.
3. Solves the full original weighted squared objective with all original inequalities directly using SciPy SLSQP, and compares decisions and full objectives. Lifts the consolidated multipliers back into the original constraint system, and checks all four KKT residuals in BOTH systems using explicit matrix constraints.

**Run 23 December 2026: all 88 cases passed** (8 hand-checkable fixtures and 80 seeded random cases, 1 or 3 cells with 2 or 3 slices; RNG seed 20261223). One additional infeasible-block rejection check passed. Previous actions were generated feasible; cases include slack budgets, active budgets, lower/upper bounds, equal static/slew bounds, zero slew and flat multiplier intervals.

| Verification metric (maximum across the 88 cases) | Measured value | Acceptance tolerance |
|---|---:|---:|
| Analytical vs exhaustive active-face action, infinity norm | 3.3306690738754696e-16 | 1e-9 |
| Analytical vs SciPy SLSQP action, infinity norm | 1.5441344269895296e-7 | 1e-6 |
| Full objective difference vs SLSQP | 4.596323321948148e-14 | 1e-9 |
| Compact KKT primal residual | 2.220446049250313e-16 | 1e-9 |
| Compact KKT dual residual | 0 | 1e-9 |
| Compact KKT stationarity residual | 4.440892098500626e-16 | 1e-9 |
| Compact KKT complementary slackness residual | 8.654895936311219e-17 | 1e-9 |
| Original five-group KKT primal residual | 2.220446049250313e-16 | 1e-9 |
| Original five-group KKT dual residual | 0 | 1e-9 |
| Original five-group KKT stationarity residual | 4.440892098500626e-16 | 1e-9 |
| Original five-group KKT complementary slackness residual | 8.654895936311219e-17 | 1e-9 |

Residual definitions for any $Gx\le c_G$:

$$
\begin{aligned}
r_{\rm primal}&=\|[Gx-c_G]_+\|_\infty,\\
r_{\rm dual}&=\|[-\eta]_+\|_\infty,\\
r_{\rm stat}&=\|2(x-b)+G^T\eta\|_\infty,\\
r_{\rm comp}&=\|\eta\odot(Gx-c_G)\|_\infty.
\end{aligned}
$$

Reproducible source: `oran_blackbox_arbiter/tests/verify_pure_qp_kkt.py`.
Raw output: `oran_blackbox_arbiter/results/C/pure_qp_kkt_verification.json`.
Python 3.12.12, NumPy 2.4.1, SciPy 1.17.0.

From the project root:

~~~powershell
python oran_blackbox_arbiter/tests/verify_pure_qp_kkt.py
~~~

**MATLAB verification status (updated after Antigravity's handoff):** The initial ChatGPT-hosted MATLAB startup failed with MathWorks service error 5202. Subsequently, Antigravity implemented the production v2 solvers and successfully ran MATLAB R2026a Update 4 (26.1.0.3312084) with Optimization Toolbox. The saved MATLAB log and report document 8 deterministic fixture/corner cases plus 80 seeded random multicell cases, 15 expanded original-constraint quadprog checks, and malformed/infeasible-input tests, all passed. Maximum QP-versus-KKT action difference was 1.8647e-9; full objective difference was 2.4649e-11; maximum analytical KKT residual was 1.1140e-13. These are the recorded Antigravity MATLAB results, not a rerun by the author of this document. See [Member C implementation and results](reports/C.md), [MATLAB test log](../oran_blackbox_arbiter/results/C/test_C_log.txt), and [case results](../oran_blackbox_arbiter/results/C/c_verification_cases.csv).

## 7. MATLAB cross-check procedure (Pure QP only)

The implemented v2 normalized solvers use the following reference procedure; retain this for independent reruns. Compare against the separately implemented compact KKT routine. Do not reintroduce the smoothing penalty. The numerical QP reference call is:

~~~matlab
d = size(U_prop,1);
b = U_prop*w;
H = 2*eye(d);
f = -2*b;
opts = optimoptions('quadprog','Display','off');
[xqp,fval,flag] = quadprog(H,f,A,h,[],[],l,r,[],opts);
assert(flag>0);
Jqp = sum(w'.*sum((xqp-U_prop).^2,1));
JfromSolver = fval + sum(w'.*sum(U_prop.^2,1));
assert(abs(Jqp-JfromSolver)<1e-8);
% Compare xqp and Jqp to analytical solution and recompute KKT residuals.
~~~

Using an expanded original A matrix in quadprog is also valid (all static, slew and budget inequalities separately) and gives a useful second MATLAB formulation check. Because the optimum is unique, action vectors should agree within the measured numerical tolerances. Retain each solver's actual exit status and actual errors, not assumed matches.

## 8. Remaining course work and limitations

- Production Member C numerical QP and analytical solver have been implemented under the v2 normalized interfaces (see qp/ and ../knowledge_base/reports/C.md). The old phase-1 solver and original shared instructions contain the previous extended-QP scope; this document supersedes that scope for Member C.
- Reproduce the hand derivations, including the multiplier scale and the certificate mapping, in the student's own notes. Attribute the AI assistance as disclosed above.
- MATLAB quadprog cross-verification on hand fixtures and seeded multicell cases is complete in the saved Antigravity evidence. Rerun these tests when integrating A and B. Preserve measured tolerances and any failures.
- Keep the model's separate power and share constraints; adding cross-coupled constraints generally destroys the block formula. Do not infer wireless QoS, robustness superiority or field performance from solver optimality alone.

**Conclusion:** the two formulations are exactly equivalent. The specialized pure-QP analytical solution was established through a KKT sufficiency proof and numerically verified on both original and consolidated constraint representations. The subsequent production MATLAB cross-check passed in the recorded Antigravity run; end-to-end integration with A and B remains outstanding.


