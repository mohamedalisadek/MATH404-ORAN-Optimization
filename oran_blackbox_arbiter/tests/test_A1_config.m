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
testGuideValues();
testValidation();
testThreeCells();
testNonfinite();
testNaNResidual();
disp('test_A1_config passed')
end

function testGuideValues()
cfg = reference_case();
assert(cfg.dt_s==.1 && cfg.tol==1e-8 && isequal(cfg.enableMILP,false))
assert(cfg.radio.B_Hz==1e6 && cfg.radio.N0_W_Hz==1e-15)
assert(cfg.radio.P0_W==50 && cfg.radio.slope==2)
end

function testValidation()
[cfg,~,~,v] = reference_case();
edits = {'Pmax_W',5;'Pmax_W',4;'dp_W',-1;'ds',-.1;'sMin',[-.1;.2];'sMin',.15; ...
    'sMin',[.1;.1;.1]};
for i = 1:size(edits,1)
    bad = cfg; bad.(edits{i,1}) = edits{i,2};
    assertError(@() build_constraints(v,bad),'core:InfeasibleConfig')
end
[~,w2] = default_config(1,2,1);
assert(norm(w2-[.40;.35]/.75,inf)<1e-12)
end

function testThreeCells()
[cfg,~,u] = default_config(3,3,1);
con = build_constraints(u,cfg);
assert(norm(con.ub-[repmat([1;.88],3,1);repmat([.90;.80],3,1)],inf)<1e-10)
assert(norm(con.lb(1:6)-repmat([.12;0],3,1),inf)<1e-10)     % power step 12/25
x = u; x(3:4) = [.8;.6];                % only cell 2 exceeds its power budget
[ok,violation] = check_action(x,con,cfg.tol);
assert(~ok && abs(violation-.2)<1e-12)
assert(isequal(find(con.Aineq*x>con.bineq+cfg.tol),2))
assertError(@() build_constraints(x,cfg),'core:InfeasibleAction')
end

function testNonfinite()
[cfg,~,~,v] = reference_case();
for name = {'Pmin_W','Pmax_W','Ptot_W','dp_W','ds','sMin'}
    for value = [NaN Inf -Inf]
        bad = cfg; bad.(name{1})(end) = value;
        assertError(@() build_constraints(v,bad),'core:InfeasibleConfig')
    end
end
end

function testNaNResidual()
[cfg,~,~,v] = reference_case();
for name = {'lb','ub','Aineq','bineq'}
    con = cfg.con; con.(name{1})(1) = NaN;
    [ok,violation] = check_action(v,con,cfg.tol);
    assert(~ok && violation==Inf,name{1})
end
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
