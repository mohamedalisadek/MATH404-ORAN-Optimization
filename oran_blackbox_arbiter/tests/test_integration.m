function test_integration()
% TEST_INTEGRATION  First integration test from MATH404_00_Integration.md.
%   Run from the project root. Without the Optimization Toolbox only the KKT
%   and radio checks run and the test reports itself incomplete.

addpath('core','lp','qp','radio','tests')
[cfg,U,w,v,obs] = reference_case();
assert(~cfg.enableMILP)
ref = cfg.con;
cfg.con = build_constraints(v,cfg);
for name = {'lb','ub','Aineq','bineq'}
    key = name{1};
    assert(isequal(size(cfg.con.(key)),size(ref.(key))))
    assert(norm(cfg.con.(key)-ref.(key),inf)<1e-10)
end
toolbox = exist('linprog','file')~=0 && exist('quadprog','file')~=0;
kt = solve_kkt(U,w,v,cfg);
solutions = {kt};
if toolbox
    lp = solve_lp(U,w,v,cfg);
    qp = solve_qp(U,w,v,cfg);
    solutions = {lp,qp,kt};
end
for item = solutions
    s = item{1};
    assert(s.feasible && s.exitflag==1 && isempty(s.admission))
    assert(isequal(size(s.action),[4 1]) && all(isfinite(s.action)))
    assert(isfinite(s.runtime_ms) && s.runtime_ms>=0)
    x = s.action;
    assert(max([0;ref.lb-x;x-ref.ub;ref.Aineq*x-ref.bineq])<=1e-6)
end
assert(norm(kt.action-[.57;.35;.595;.335],inf)<1e-6)
assert(abs(kt.objective-.25135)<1e-6)
if toolbox
    assert(abs(lp.objective-.72)<1e-6)
    assert(norm(lp.action-[.4;.2;.5;.3],inf)<1e-6)
    assert(norm(qp.action-[.57;.35;.595;.335],inf)<1e-6)
    assert(norm(qp.action-kt.action,inf)<1e-6)
    assert(abs(qp.objective-.25135)<1e-6)
    assert(abs(qp.objective-kt.objective)<1e-6)
end
[proj,info] = project_blocks([.6;.4;.65;.50],ref,cfg.tol);
assert(info.converged && norm(proj-[.6;.4;.575;.425],inf)<1e-6)
% Use exact physical values for the independent radio fixture.
k = evaluate_radio([15;10;.50;.30],obs,cfg);
assert(abs(k.energy_J-10)<1e-8 && abs(k.bitsPerJ-12000)<1e-6)
if ~toolbox
    disp('INCOMPLETE: LP and QP not run')
    return
end
physical = to_physical(lp.action,cfg);
assert(norm(physical-[15;10;.50;.30],inf)<1e-5)
kEnd = evaluate_radio(physical,obs,cfg);
assert(abs(kEnd.bitsPerJ-12000)<.1)
disp('Core one-cell integration passed')
end
