function test_A3_solvers()
% TEST_A3_SOLVERS  Projected baselines and independent action checks (Task 3).

[cfg,U,w,v] = reference_case(); cfg.con = build_constraints(v,cfg);

% Guide table: priority and average actions, and KKT agreement on equal weights.
p = run_baseline('priority',U,w,v,cfg); a = run_baseline('average',U,w,v,cfg);
assert(norm(p.action-[1;.2;.8;.2],inf)<1e-6)
assert(norm(a.action-[8/15;.4;17/30;11/30],inf)<1e-6)
k = solve_kkt(U,ones(3,1)/3,v,cfg);
assert(norm(k.action-a.action,inf)<1e-6)

% Infeasible targets are moved onto the limits by the projection.
U2 = U; U2(:,1) = [1;1;.9;.9];
p2 = run_baseline('priority',U2,w,v,cfg);
assert(norm(p2.action-[.6;.6;.5;.5],inf)<1e-6)
a2 = run_baseline('average',U2,w,v,cfg);
assert(norm(a2.action-[8/15;2/3;.5;.5],inf)<1e-6)
assert(check_action(p2.action,cfg.con,cfg.tol) && check_action(a2.action,cfg.con,cfg.tol))

% Shared sol fields. The objective uses the supplied weights, not the mean.
for s = [p a]
    assert(isempty(setxor(fieldnames(s),{'action';'objective';'runtime_ms'; ...
        'feasible';'exitflag';'admission';'info'})))
    assert(s.feasible && s.exitflag==1 && isempty(s.admission))
    assert(isfinite(s.runtime_ms) && s.runtime_ms>=0)
    assert(ischar(s.info.method) && ischar(s.info.message))
    J = 0;
    for j = 1:3
        J = J + w(j)*sum((s.action-U(:,j)).^2);
    end
    assert(abs(s.objective-J)<1e-12)
end

% Tied highest weights select the first tied column, which is then projected.
t = run_baseline('priority',U,[.4;.4;.2],v,cfg);
assert(norm(t.action-p.action,inf)<1e-12)
t = run_baseline('priority',U,[.2;.4;.4],v,cfg);
assert(norm(t.action-U(:,2),inf)<1e-12)

% A failed projection returns no action and keeps the projection's message.
bad = cfg; bad.con.lb = [.9;.9;.2;.2];             % power floors exceed the budget
[~,proj] = project_blocks(U*w,bad.con,bad.tol);
for name = {'priority','average'}
    f = run_baseline(name{1},U,w,v,bad);
    assert(isequal(size(f.action),[4 1]) && all(isnan(f.action)))
    assert(isnan(f.objective) && ~f.feasible && f.exitflag<0 && isempty(f.admission))
    assert(contains(f.info.message,'Infeasible block 1'))
end
assert(strcmp(run_baseline('average',U,w,v,bad).info.message,proj.message))

assertError(@() run_baseline('median',U,w,v,cfg),'core:UnknownBaseline')

% Independent validation against the current bounds and cell budgets.
[ok,viol] = check_action(a.action,cfg.con,cfg.tol);
assert(ok && islogical(ok) && viol<=cfg.tol)
[ok,viol] = check_action([.4;.2;.5;.5],cfg.con,cfg.tol);      % share budget met
assert(ok && viol==0)
[ok,viol] = check_action([.4;.2;.5+1e-7;.5],cfg.con,cfg.tol); % radio would throw
assert(~ok && abs(viol-1e-7)<1e-12)
[ok,viol] = check_action([.05;.2;.5;.3],cfg.con,cfg.tol);     % below lb = .12
assert(~ok && abs(viol-.07)<1e-12)
[ok,viol] = check_action([.2;.2;.95;.05],cfg.con,cfg.tol);    % ub .90, lb .20
assert(~ok && abs(viol-.15)<1e-12)
for x = {[NaN;.2;.5;.3],[.4;Inf;.5;.3],[.4;.2;.5],[.4 .2 .5 .3],[]}
    [ok,viol] = check_action(x{1},cfg.con,cfg.tol);
    assert(~ok && viol==Inf)
end
disp('test_A3_solvers passed')
end

function assertError(fn,id)
try
    fn();
catch err
    assert(strcmp(err.identifier,id),'Expected %s, got %s: %s',id,err.identifier,err.message)
    return
end
error('test_A3_solvers:NoError','Expected error %s, none raised.',id)
end
