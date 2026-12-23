"""Independent verification of the PURE QP mathematical derivation.
ChatGPT-assisted verification harness; not the production MATLAB solver.
Uses bisection from the derived formula, an exhaustive active-face oracle
on the original (unconsolidated) inequalities, and SciPy SLSQP on the
original weighted squared objective and original inequalities.
"""
import itertools
import json
from pathlib import Path
import platform

import numpy as np
import scipy
from scipy.optimize import minimize

TOL = 1e-9
SOLVER_TOL = 1e-6

def original_problem(L, U, v, delta, A, h):
    I = np.eye(len(v))
    # Keep static and slew limits separate (C1/C4 and C5); C2/C3 are A.
    G = np.vstack((-I, I, -I, I, A))
    c = np.concatenate((-L, U, delta-v, v+delta, h))
    return G, c

def block_formula(b, l, r, B):
    if np.any(l > r) or np.sum(l) > B + 1e-12:
        raise ValueError("Infeasible block")
    x = np.clip(b, l, r)
    if x.sum() <= B:
        t = 0.0
    else:
        lo = 0.0
        hi = max(0.0, float(np.max(b-l)))
        for _ in range(80):
            t = (lo+hi)/2
            if np.clip(b-t,l,r).sum() > B:
                lo = t
            else:
                hi = t
        t = hi
        x = np.clip(b-t,l,r)
    # These are multipliers for the ORIGINAL unscaled pure objective.
    z = b-t
    return x, 2*t, 2*np.maximum(l-z,0), 2*np.maximum(z-r,0)

def active_face_oracle(b,G,h):
    # Independent finite enumeration: project onto each affine face of the
    # ORIGINAL polytope, keep feasible candidates, and minimize distance.
    # No clipping, combined bounds, or root/bisection algorithm used.
    best = None
    best_objective = np.inf
    n = len(b)
    for size in range(n+1):
        for ids in itertools.combinations(range(len(h)),size):
            if size == 0:
                x = b.copy()
            else:
                D = G[list(ids)]
                if np.linalg.matrix_rank(D) != size:
                    continue
                multiplier = np.linalg.solve(D@D.T, D@b-h[list(ids)])
                x = b-D.T@multiplier
            if np.max(G@x-h) > 1e-10:
                continue
            value = np.sum((x-b)**2)
            if value < best_objective:
                best, best_objective = x, value
    if best is None:
        raise AssertionError("Oracle found no feasible candidate")
    return best

def residuals(grad, G, h, x, y):
    return {
        "primal": float(max(0, np.max(G@x-h))),
        "dual": float(max(0, -np.min(y))),
        "stationarity": float(np.max(abs(grad + G.T@y))),
        "complementarity": float(np.max(abs(y*(G@x-h)))),
    }

def verify(name, P, w, L, U, v, delta, A, h, expected=None):
    n=len(v); k=len(h)
    b=P@w
    G,c=original_problem(L,U,v,delta,A,h)
    assert np.max(G@v-c)<1e-10, "prev action must be feasible"
    l=np.maximum(L,v-delta); r=np.minimum(U,v+delta)
    x=np.zeros(n); oracle=np.zeros(n); mu=np.zeros(n); nu=np.zeros(n); lam=np.zeros(k)
    assert np.all((A==0)|(A==1)) and np.all(A.sum(axis=0)==1)
    for j,row in enumerate(A):
        i=np.flatnonzero(row)
        x[i],lam[j],mu[i],nu[i]=block_formula(b[i],l[i],r[i],h[j])
        # Extract the constraints acting only on this block from the
        # original unconsolidated matrix (do not use l,r in the oracle).
        others=np.delete(G,i,axis=1)
        use=(np.count_nonzero(others,axis=1)==0)&(np.count_nonzero(G[:,i],axis=1)>0)
        oracle[i]=active_face_oracle(b[i],G[use][:,i],c[use])

    def obj(z):
        return float(np.sum((z[:,None]-P)**2*w))
    def grad(z):
        return 2*((z[:,None]-P)@w)
    numerical=minimize(obj,v, jac=grad,method="SLSQP",
        constraints=[{"type":"ineq","fun":lambda z:c-G@z,"jac":lambda z:-G}],
        options={"ftol":1e-13,"maxiter":500})
    if not numerical.success:
        raise AssertionError(f"{name}: SLSQP failed: {numerical.message}")

    # Lift multipliers back to original static/slew constraints. In a tie,
    # allocate all effective-bound multiplier to the static inequality.
    static_lower=L>=v-delta
    static_upper=U<=v+delta
    y=np.concatenate((mu*static_lower,nu*static_upper,
        mu*~static_lower,nu*~static_upper,lam))
    Gc=np.vstack((-np.eye(n),np.eye(n),A))
    hc=np.concatenate((-l,r,h))
    yc=np.concatenate((mu,nu,lam))
    rc=residuals(grad(x),Gc,hc,x,yc)
    ro=residuals(grad(x),G,c,x,y)
    diffa=float(np.max(abs(x-oracle)))
    diffn=float(np.max(abs(x-numerical.x)))
    diffJ=abs(obj(x)-obj(numerical.x))
    assert diffa<TOL,(name,"oracle",diffa)
    assert diffn<SOLVER_TOL,(name,"numerical",diffn)
    assert diffJ<TOL,(name,"objective",diffJ)
    assert max(rc.values())<TOL,(name,"consolidated",rc)
    assert max(ro.values())<TOL,(name,"original",ro)
    if expected is not None:
        assert np.max(abs(x-expected))<TOL,(name,"expected",x,expected)
    return {"name":name,"dimension":n,"action":x.tolist(),"weighted_mean":b.tolist(),
        "full_objective":obj(x),"active_face_max_error":diffa,"slsqp_max_error":diffn,
        "objective_difference_slsqp":diffJ,"consolidated_kkt":rc,"original_kkt":ro,
        "budget_multipliers":lam.tolist()}

def case(name,b,L,U,v,delta,B,expected):
    b,L,U,v,delta=map(lambda x:np.array(x,dtype=float),(b,L,U,v,delta))
    return verify(name,np.column_stack((b,b)),np.array([.6,.4]),L,U,v,delta,
        np.ones((1,len(b))),np.array([B]),np.array(expected))

def main():
    results=[]
    P=np.array([[1,.2,.4],[.2,.2,.8],[.8,.5,.4],[.2,.3,.6]])
    w=np.array([.4,.35,.25]); L=np.array([0,0,.15,.2]); U=np.ones(4)
    v=np.array([.6,.4,.55,.45]); delta=np.array([.48,.48,.35,.35])
    A=np.array([[1,1,0,0],[0,0,1,1]]); h=np.array([1.2,1.])
    results.append(verify("shared_fixture",P,w,L,U,v,delta,A,h,np.array([.57,.35,.595,.335])))
    assert abs(results[0]["full_objective"]-.25135)<TOL
    results.append(case("active_budget",[.65,.5],[0,0],[1,1],[.5,.5],[1,1],1,[.575,.425]))
    results.append(case("budget_and_lower_bound",[.65,.5],[.6,0],[1,1],[.6,.4],[1,1],1,[.6,.4]))
    results.append(case("upper_bound_slack_budget",[.9,.2],[0,0],[.7,1],[.5,.3],[1,1],1,[.7,.2]))
    results.append(case("flat_multiplier_interval",[1,.3],[0,.2],[.6,1],[.6,.2],[1,1],.8,[.6,.2]))
    results.append(case("budget_and_upper_bound",[.95,.8,.6],[0,.1,.1],[.2,1,1],[.2,.4,.4],[1,1,1],1,[.2,.5,.3]))
    results.append(case("zero_slew_fixed_coordinate",[.9,.7],[0,0],[1,1],[.4,.3],[0,.5],1,[.4,.6]))
    results.append(case("tied_bound_sources",[.1,.9],[.2,0],[1,.8],[.4,.6],[.2,.2],1,[.2,.8]))
    # A deliberately infeasible block must be rejected.
    try:
        block_formula(np.array([.5,.5]),np.array([.6,.6]),np.ones(2),1.)
        raise AssertionError("infeasible block accepted")
    except ValueError:
        pass

    rng=np.random.default_rng(20261223)
    for t in range(80):
        M=1 if t%2==0 else 3
        N=2 if t%4<2 else 3
        q=M*N; d=2*q; K=3+t%4
        A=np.zeros((2*M,d)); h=np.r_[np.full(M,.6*N),np.ones(M)]
        L=np.r_[np.zeros(q),np.full(q,.1)]
        U=np.ones(d); v=np.zeros(d)
        for j in range(2*M):
            idx=np.arange(j*N,(j+1)*N)
            A[j,idx]=1
            # Construct feasible previous action without using derived solver.
            raw=rng.uniform(.05,1,N)
            spare=min(h[j]-L[idx].sum(),float(np.min(1-L[idx])))*rng.uniform(.1,.99)
            v[idx]=L[idx]+spare*raw/raw.sum()
        delta=rng.uniform(.05,.6,d)
        P=rng.random((d,K)); w=rng.random(K)+.01; w/=w.sum()
        results.append(verify(f"random_{t:02d}_M{M}_N{N}",P,w,L,U,v,delta,A,h))

    summary={
        "status":"all passed","case_count":len(results),"named_cases":8,"seeded_random_cases":80,
        "infeasible_rejection_check":"passed","seed":20261223,"python":platform.python_version(),
        "numpy":np.__version__,"scipy":scipy.__version__,
        "max_active_face_error":max(r["active_face_max_error"] for r in results),
        "max_slsqp_error":max(r["slsqp_max_error"] for r in results),
        "max_objective_difference_slsqp":max(r["objective_difference_slsqp"] for r in results),
        "max_consolidated_kkt":{k:max(r["consolidated_kkt"][k] for r in results) for k in results[0]["consolidated_kkt"]},
        "max_original_kkt":{k:max(r["original_kkt"][k] for r in results) for k in results[0]["original_kkt"]},
    }
    out=Path(__file__).resolve().parents[1]/"results"/"C"/"pure_qp_kkt_verification.json"
    out.parent.mkdir(parents=True,exist_ok=True)
    out.write_text(json.dumps({"summary":summary,"cases":results},indent=2),encoding="utf-8")
    print(json.dumps(summary,indent=2))
    for r in results[:8]:
        print(r["name"],r["action"],"J =",r["full_objective"])
    print("Saved",out)

if __name__=="__main__":
    main()

