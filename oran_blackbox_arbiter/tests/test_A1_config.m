function test_A1_config()
% TEST_A1_CONFIG  Configuration, fixture, constraints and conversion (Task 1).

% Guide fixture: bounds, budgets and watts.
[cfg,U,w,v,obs] = reference_case();
assert(~isfield(cfg,'rho') && cfg.N==2 && cfg.K==3 && isequal(size(U),[4 3]))
assert(isequal(w,[.40;.35;.25]) && isequal(v,[.60;.40;.55;.45]))
con = build_constraints(v,cfg);
assert(norm(con.lb-[.12;0;.20;.20],inf)<1e-10)
assert(norm(con.ub-[1;.88;.90;.80],inf)<1e-10)
assert(isequal(con.Aineq,[1 1 0 0;0 0 1 1]) && norm(con.bineq-[1.2;1],inf)<1e-10)
assert(norm(to_physical([.4;.2;.5;.3],cfg)-[15;10;.5;.3],inf)<1e-10)

% The fixture's literal cfg.con matches the builder.
assert(norm(cfg.con.lb-con.lb,inf)<1e-10 && norm(cfg.con.ub-con.ub,inf)<1e-10)
assert(isequal(cfg.con.Aineq,con.Aineq) && norm(cfg.con.bineq-con.bineq,inf)<1e-10)

% The radio model accepts the fixture as configured.
kpi = evaluate_radio(to_physical(v,cfg),obs,cfg);
assert(numel(kpi.served_bps)==2 && all(isfinite(kpi.served_bps)))

% Three cells: cell-major indexing.
[c3,w3,u3] = default_config(3,5,10);
assert(c3.M==3 && c3.K==5 && c3.T==10 && ~isfield(c3,'rho') && ~c3.enableMILP)
assert(isequal(u3,[repmat([.60;.40],3,1);repmat([.55;.45],3,1)]))
x = u3; x(3) = .9; x(9) = .25;                 % cell 2, slice 1
p = to_physical(x,c3);
assert(abs(p(3)-27.5)<1e-10 && p(9)==.25)
con3 = build_constraints(u3,c3);
assert(isequal(size(con3.Aineq),[6 12]) && isequal(find(con3.Aineq(2,:)),[3 4]))
assert(isequal(find(con3.Aineq(5,:)),[9 10]) && abs(sum(w3)-1)<1e-12)
assert(isequal(size(con3.bineq),[6 1]) && all(con3.Aineq*u3<=con3.bineq))
assert(norm(con3.lb(7:12)-repmat([.20;.20],3,1),inf)<1e-10)

% Repeated roles split the role total equally.
assert(norm(w3-[.20;.175;.25;.20;.175],inf)<1e-12)

% Infeasible configurations and initial actions stop with named errors.
bad = cfg; bad.Ptot_W = 9;
assertError(@() build_constraints(v,bad),'core:InfeasibleConfig')
bad = cfg; bad.sMin = [.6;.6];
assertError(@() build_constraints(v,bad),'core:InfeasibleConfig')
assertError(@() build_constraints([1;1;.5;.5],cfg),'core:InfeasibleAction') % power budget
assertError(@() build_constraints([.6;.4;.6;.5],cfg),'core:InfeasibleAction') % share budget
assertError(@() build_constraints([.6;.4;.1;.45],cfg),'core:InfeasibleAction') % share floor
assertError(@() build_constraints([-.1;.4;.55;.45],cfg),'core:InfeasibleAction')
assertError(@() build_constraints([NaN;.4;.55;.45],cfg),'core:InfeasibleAction')
assertError(@() build_constraints([.6;.4],cfg),'core:InfeasibleAction')
disp('test_A1_config passed')
end

function assertError(fn,id)
try
    fn();
catch err
    assert(strcmp(err.identifier,id),'Expected %s, got %s: %s',id,err.identifier,err.message)
    return
end
error('test_A1_config:NoError','Expected error %s, none raised.',id)
end
