function test_A4_run_case()
% TEST_A4_RUN_CASE  Single-case runner: loop, fallbacks and outputs (Task 4).

testTenSteps();
testForcedFailure();
testRejected();
testTieIncomplete();
testOvershoot();
testMethodOrder();
testFaultAndOptions();
testReplayPrev();
testStopped();
testUnavailable();
testNoLicense();
testInvalidOptions();
testMissingFields();
testInfeasibleConfig();
disp('test_A4_run_case passed')
end

function testTenSteps()
columns = {'run_id','seed','scenario','method','t','faultyWeight','exitflag', ...
    'fallback','runtime_ms','maxViolation','Jabs','Jsq','movement', ...
    'served_bps_total','energy_J','allocatedMean'};
for M = [1 3]
    [cfg,w,u0,trace] = setup(M,10);
    for name = methodNames()
        res = run_case(cfg,name{1},trace,w,u0,[],struct());
        r = res.rows;
        assert(strcmp(res.status,'ok'),'%s M=%d: %s',name{1},M,res.status)
        assert(isequal(r.Properties.VariableNames,columns) && height(r)==10)
        assert(max(r.maxViolation)<=1e-8 && ~any(r.fallback))
        assert(isempty(res.log) && ~res.mock && ~any(res.tieIncomplete))
        assert(all(r.method==name{1}) && isequal(r.t,(1:10).'))
        assert(all(isfinite(r.runtime_ms) & r.runtime_ms>=0))
        assert(isequal(size(res.X),[4*M 10]) && isequal(size(res.U),[4*M 3 10]))
        assert(isequal(size(res.loop_ms),[10 1]) && all(res.loop_ms>=r.runtime_ms))
        assert(isequal(res.kpi.Properties.VariableNames, ...
            {'demandSatisfaction','bitsPerJ','jain'}) && height(res.kpi)==10)

        % Every logged number follows from the executed action of that step.
        v = u0;
        for t = 1:10
            x = res.X(:,t); U = res.U(:,:,t);
            c = cfg; c.con = build_constraints(v,cfg);
            [ok,viol] = check_action(x,c.con,cfg.tol);
            assert(ok && r.maxViolation(t)==viol)
            assert(isequal(U,propose_actions(trace(t),v,cfg)))
            assert(abs(r.Jabs(t)-sum(abs(x-U),1)*w)<1e-12)
            assert(abs(r.Jsq(t)-sum((x-U).^2,1)*w)<1e-12)
            assert(abs(r.movement(t)-sum(abs(x-v)))<1e-12)
            k = evaluate_radio(to_physical(x,cfg),trace(t),cfg);
            assert(r.served_bps_total(t)==sum(k.served_bps) && r.energy_J(t)==k.energy_J)
            assert(r.allocatedMean(t)==mean(k.allocatedShare))
            assert(res.kpi.bitsPerJ(t)==k.bitsPerJ && res.kpi.jain(t)==k.jain)
            assert(res.kpi.demandSatisfaction(t)==k.demandSatisfaction)
            v = x;
        end
    end
end
assertError(@() run_case(cfg,'median',trace,w,u0,[],struct()),'core:UnknownMethod')
end

function testForcedFailure()
[cfg,w,u0,trace] = setup(1,5);
res = run_case(cfg,throwAtThird(),trace,w,u0,[],struct());
r = res.rows;
assert(strcmp(res.status,'ok') && height(r)==5)
assert(isequal(r.fallback,logical([0;0;1;0;0])))
assert(r.exitflag(3)==-99 && isnan(r.runtime_ms(3)))
assert(isequal(res.X(:,3),res.X(:,2)) && r.movement(3)==0)
assert(~isequal(res.X(:,4),res.X(:,3)))     % the loop goes on afterwards
assert(numel(res.log)==1 && contains(res.log{1},'step 3') ...
    && contains(res.log{1},'qp:Forced'))
end

function testRejected()
% A valid action is still refused when the solver reports failure.
[cfg,w,u0,trace] = setup(1,2);
edits = {{'feasible',false},{'exitflag',-2},{'action',nan(4,1)},{'action',[.5;.5]}};
flags = [1 -2 1 1];
for i = 1:numel(edits)
    h = @(U,w,v,c) edited(solve_kkt(U,w,v,c),edits{i}{:});
    res = run_case(cfg,h,trace,w,u0,[],struct());
    assert(all(res.rows.fallback) && all(res.rows.exitflag==flags(i)))
    assert(isequal(res.X,[u0 u0]) && numel(res.log)==2)
    assert(all(res.rows.maxViolation<=cfg.tol) && ~any(res.tieIncomplete))
end
end

function testTieIncomplete()
[cfg,w,u0,trace] = setup(1,3);
h = @(U,w,v,c) edited(solve_kkt(U,w,v,c),'exitflag',0);
res = run_case(cfg,h,trace,w,u0,[],struct());
ref = run_case(cfg,'kkt',trace,w,u0,[],struct());
assert(isequal(res.X,ref.X) && ~isequal(res.X(:,1),u0))
assert(~any(res.rows.fallback) && all(res.rows.exitflag==0))
assert(isequal(res.tieIncomplete,true(3,1)))
assert(numel(res.log)==3 && all(contains(res.log, ...
    'solver stopped early (exitflag 0)')))
assert(~any(contains(res.log,'tie')))
% The solver's own message is passed on when there is one.
h = @(U,w,v,c) edited(edited(solve_kkt(U,w,v,c),'exitflag',0), ...
    'info',struct('message','iteration limit'));
res = run_case(cfg,h,trace,w,u0,[],struct());
assert(strcmp(res.log{1},'step 1: solver stopped early (exitflag 0): iteration limit'))
h = @(U,w,v,c) edited(edited(solve_kkt(U,w,v,c),'exitflag',0),'info',struct());
res = run_case(cfg,h,trace,w,u0,[],struct());
assert(strcmp(res.log{1},'step 1: solver stopped early (exitflag 0)'))
end

function testOvershoot()
% Share sum 1+1e-7 passes the guide's 1e-6 test but evaluate_radio throws.
[cfg,w,u0,trace] = setup(1,2);
h = @(U,w,v,c) edited(solve_kkt(U,w,v,c),'action',v+[0;0;0;1e-7]);
res = run_case(cfg,h,trace,w,u0,[],struct());
assert(strcmp(res.status,'ok') && all(res.rows.fallback) && all(res.rows.exitflag==1))
assert(isequal(res.X,[u0 u0]) && numel(res.log)==2)
end

function testMethodOrder()
[cfg,w,u0,trace] = setup(1,5);
names = methodNames();
opts = struct('seed',1,'scenario','light','run_id','order');
for i = 1:5
    a{i} = run_case(cfg,names{i},trace,w,u0,[],opts);        %#ok<AGROW>
end
for i = 5:-1:1
    b = run_case(cfg,names{i},trace,w,u0,[],opts);
    assert(isequaln(removevars(a{i}.rows,'runtime_ms'),removevars(b.rows,'runtime_ms')))
    assert(isequal(a{i}.X,b.X) && isequal(a{i}.U,b.U) && isequaln(a{i}.kpi,b.kpi))
end
end

function testFaultAndOptions()
[cfg,w,u0,trace] = setup(1,4);
clean = run_case(cfg,'kkt',trace,w,u0,struct('kind','none'),struct());
r = clean.rows;
assert(all(isnan(r.faultyWeight) & isnan(r.seed) & r.run_id=="" & r.scenario==""))

fault = struct('kind','spike','xapp',2,'start',3,'rate',0);
opts = struct('seed',7,'scenario','step','run_id','r1','mock',true);
res = run_case(cfg,'kkt',trace,w,u0,fault,opts);
r = res.rows;
assert(res.mock && all(r.faultyWeight==w(2)) && all(r.seed==7))
assert(all(r.run_id=="r1" & r.scenario=="step"))
assert(isequal(res.U(:,:,1:2),clean.U(:,:,1:2)) && all(res.U(:,2,3)==1))
assert(isequal(res.U(:,[1 3],3),clean.U(:,[1 3],3)))
assert(~isequal(res.X(:,3),clean.X(:,3)))

% Undefined ratios stay NaN.
[trace.demand_bps] = deal(zeros(2,1));
res = run_case(cfg,'kkt',trace,w,u0,[],struct());
assert(all(isnan(res.kpi.demandSatisfaction) & isnan(res.kpi.jain)))
assert(all(res.kpi.bitsPerJ==0) && strcmp(res.status,'ok'))
end

function testReplayPrev()
[cfg,w,u0,trace] = setup(1,3);
prev = [u0, u0+[.05;-.05;-.02;.02], u0-[.1;-.1;.03;-.03]];
res = run_case(cfg,'kkt',trace,w,u0,[],struct('replayPrev',prev));
for t = 1:3
    c = cfg; c.con = build_constraints(prev(:,t),cfg);
    U = propose_actions(trace(t),prev(:,t),cfg);
    s = solve_kkt(U,w,prev(:,t),c);
    assert(isequal(res.U(:,:,t),U) && isequal(res.X(:,t),s.action))
    assert(abs(res.rows.movement(t)-sum(abs(s.action-prev(:,t))))<1e-12)
end
% A failed step falls back to the replayed action, not the last executed one.
res = run_case(cfg,throwAtThird(),trace,w,u0,[],struct('replayPrev',prev));
assert(res.rows.fallback(3) && isequal(res.X(:,3),prev(:,3)))
end

function testStopped()
[cfg,w,u0,trace] = setup(1,4);
prev = repmat(u0,1,4); prev(:,3) = [1;1;.6;.4];    % powers exceed the cell budget
res = run_case(cfg,'kkt',trace,w,u0,[],struct('replayPrev',prev));
assert(strcmp(res.status,'stopped') && height(res.rows)==2 && height(res.kpi)==2)
assert(isequal(size(res.X),[4 2]) && isequal(size(res.U),[4 3 2]))
assert(numel(res.loop_ms)==2 && numel(res.tieIncomplete)==2)
assert(numel(res.log)==1 && contains(res.log{1},'step 3') ...
    && contains(res.log{1},'core:InfeasibleAction'))

res = run_case(cfg,'kkt',trace,w,[1;1;.6;.4],[],struct());
assert(strcmp(res.status,'stopped') && height(res.rows)==0 && width(res.rows)==16)
end

function testUnavailable()
[cfg,w,u0,trace] = setup(1,2);
old = path;
restore = onCleanup(@() path(old));
for f = {'linprog','quadprog'}
    if exist(f{1},'file'), rmpath(fileparts(which(f{1}))); end   % may share a folder
end
for name = {'lp','qp'}
    res = run_case(cfg,name{1},trace,w,u0,[],struct());
    assert(strcmp(res.status,'unavailable') && height(res.rows)==0)
    assert(numel(res.log)==1 && isempty(res.X))
end
res = run_case(cfg,'kkt',trace,w,u0,[],struct());
assert(strcmp(res.status,'ok') && height(res.rows)==2)
end

function testNoLicense()
[cfg,w,u0,trace] = setup(1,2);
folder = tempname;
mkdir(folder);
file = fopen(fullfile(folder,'license.m'),'w');
fprintf(file,'function ok = license(varargin)\nok = 0;\nend\n');
fclose(file);
old = path;
state = warning('off','MATLAB:dispatcher:nameConflict');
restore = onCleanup(@() restoreState(old,state,folder));
addpath(folder);
for name = {'lp','qp'}
    res = run_case(cfg,name{1},trace,w,u0,[],struct());
    assert(strcmp(res.status,'unavailable') && height(res.rows)==0)
end
res = run_case(cfg,'kkt',trace,w,u0,[],struct());
assert(strcmp(res.status,'ok'))
end

function restoreState(old,state,folder)
path(old);
warning(state);
rmdir(folder,'s');
end

function testInvalidOptions()
[cfg,w,u0,trace] = setup(1,3);
bad = {struct('replayprev',repmat(u0,1,3)), struct('replayPrev',repmat(u0,1,2)), ...
    struct('replayPrev',repmat(u0,1,4)), struct('replayPrev',u0.')};
for i = 1:numel(bad)
    assertError(@() run_case(cfg,'kkt',trace,w,u0,[],bad{i}),'core:InvalidOptions')
end
end

function testMissingFields()
[cfg,w,u0,trace] = setup(1,2);
for field = {'action','exitflag','feasible','runtime_ms'}
    h = @(U,w,v,c) rmfield(solve_kkt(U,w,v,c),field{1});
    res = run_case(cfg,h,trace,w,u0,[],struct());
    assert(strcmp(res.status,'ok') && all(res.rows.fallback))
    assert(all(res.rows.exitflag==-99) && isequal(res.X,[u0 u0]))
    assert(numel(res.log)==2 && contains(res.log{1},field{1}))
end
end

function testInfeasibleConfig()
[cfg,w,u0,trace] = setup(1,2);
cfg.Ptot_W = 9;
assertError(@() run_case(cfg,'kkt',trace,w,u0,[],struct()),'core:InfeasibleConfig')
end

function names = methodNames()
names = {'priority','average','lp','qp','kkt'};
end

function [cfg,w,u0,trace] = setup(M,T)
[cfg,w,u0] = default_config(M,3,T);
trace = make_trace(cfg,1);
end

function sol = edited(sol,field,value)
sol.(field) = value;
end

function h = throwAtThird()
calls = 0;
h = @solve;
    function sol = solve(U,w,v,cfg)
        calls = calls + 1;
        if calls == 3
            error('qp:Forced','Forced failure.');
        end
        sol = solve_kkt(U,w,v,cfg);
    end
end

function assertError(fn,id)
try
    fn();
catch err
    assert(strcmp(err.identifier,id),'Expected %s, got %s: %s',id,err.identifier,err.message)
    return
end
error('test_A4_run_case:NoError','Expected error %s, none raised.',id)
end
