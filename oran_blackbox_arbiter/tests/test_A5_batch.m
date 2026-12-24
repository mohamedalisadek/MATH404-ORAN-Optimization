function test_A5_batch()
% TEST_A5_BATCH  Paired batch runner and summary metrics (Task 5).
% Writes only to tempname folders, which are removed afterwards.

testMetrics();
testResponseSteps();
testStoppedSummary();
testPaired();
testHiddenClean();
testFiles();
testDemand();
testLoad();
testLightSpike();
testStepSensitivity();
testQpKktDiff();
testFailingSolver();
testOutDir();
testCellShapes();
testInvalidSpec();
testStepIndex();
testWeights();
testZeroDemand();
testRepeatable();
testMockBlocked();
testUnavailable();
disp('test_A5_batch passed')
end

function testMetrics()
Xc = zeros(4,2);
Xf = [zeros(4,1) .4*ones(4,1)];
clean = fakeRes(Xc);
fault = fakeRes(Xf);
s = summarize_runs(clean,fault,100,[]);
assert(isequal(fieldnames(s).',metricNames()))
assert(abs(s.meanDeviation-.2)<1e-12 && abs(s.peakDeviation-.4)<1e-12)
assert(abs(s.TV-.4)<1e-12 && isnan(s.responseSteps))
assert(isnan(summarize_runs(fakeRes(zeros(4,1)),fakeRes(ones(4,1)),100,[]).TV))

% Without a fault run there is nothing to deviate from.
s = summarize_runs(fault,[],100,[]);
assert(isnan(s.meanDeviation) && isnan(s.peakDeviation) && abs(s.TV-.4)<1e-12)

% Everything else describes the fault run.
res = fakeRes(zeros(2,4));
res.rows.runtime_ms = [10;NaN;200;30];
res.rows.fallback = logical([0;1;0;1]);
res.rows.served_bps_total = [1;2;3;6];
res.rows.energy_J = [1;1;1;7];
res.kpi.bitsPerJ = [4;4;4;.5];                      % bits 4, 4, 4, 3.5
res.kpi.demandSatisfaction = [.5;NaN;1;NaN];
res.kpi.jain = nan(4,1);
res.rows.maxViolation = [0;1e-9;-1;0];
res.rows.Jabs = [1;2;3;6];
res.rows.Jsq = [1;1;1;5];
res.tieIncomplete = logical([1;0;1;0]);
res.loop_ms = [11;12;13;100];
s = summarize_runs(fakeRes(zeros(2,4)),res,100,[]);
assert(s.medianMs==30 && s.p95Ms==200 && s.p99Ms==200)
assert(s.missedFraction==.5 && s.loopMedianMs==12.5)
assert(s.fallbackCount==2 && s.nanCount==6)
assert(abs(s.bitsPerJ-15.5/10)<1e-12)               % totals, not a mean of ratios
assert(s.servedMean_bps==3 && s.demandSatisfaction==.75 && isnan(s.jain))
assert(s.maxViolation==1e-9 && s.meanJabs==3 && s.meanJsq==2 && s.incompleteCount==2)
% A step whose solver threw has no runtime and counts as missed.
assert(summarize_runs(res,[],250,[]).missedFraction==.25)
end

function testResponseSteps()
% The last 20% of 10 steps is steps 9 and 10, where the action is .9.
x = [0 0 0 .9 .5 .86 .9 .9 .9 .9];
X = [x; .2*ones(1,10)];
assert(summarize_runs(fakeRes(X),[],100,4).responseSteps==2)    % leaves once
assert(summarize_runs(fakeRes(X),[],100,7).responseSteps==0)    % already there
assert(isnan(summarize_runs(fakeRes(X),[],100,[]).responseSteps))
X(1,:) = [0 0 0 .5 .5 .5 .5 .5 .5 .9];              % mean .7, never within .05
assert(isnan(summarize_runs(fakeRes(X),[],100,4).responseSteps))
end

function testStoppedSummary()
[cfg,w,u0] = default_config(1,3,4);
trace = make_trace(cfg,1);
full = run_case(cfg,'kkt',trace,w,u0,[],struct());
prev = repmat(u0,1,4); prev(:,3) = [1;1;.6;.4];     % powers exceed the cell budget
res = run_case(cfg,'kkt',trace,w,u0,[],struct('replayPrev',prev));
assert(strcmp(res.status,'stopped'))
s = summarize_runs(full,res,100,[]);
assert(isnan(s.meanDeviation) && isnan(s.peakDeviation))    % runs do not match up
assert(isfinite(s.TV) && isfinite(s.medianMs) && s.fallbackCount==0)
res = run_case(cfg,'kkt',trace,w,[1;1;.6;.4],[],struct());  % stops with no step
s = summarize_runs(res,[],100,3);
assert(all(structfun(@isnan,s)))
end

function testPaired()
spec = baseSpec();
spec.scenarios = {'clean','spike','drift'};
[out,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
assert(height(out.summary)==2*2*3 && height(out.rows)==2*2*3*spec.T)

[cfg,~,~] = default_config(1,3,spec.T);
cfg.radio.scenario = 'congestion';
start = 3;                                          % floor(6/2)
for seed = spec.seeds
    hit = [saved.traces.seed]==seed;
    assert(nnz(hit)==1 && isequal(saved.traces(hit).trace,make_trace(cfg,seed)))
    for method = spec.methods
        c = findCase(saved,seed,'clean',method{1});
        p = findCase(saved,seed,'spike',method{1});
        r = findCase(saved,seed,'drift',method{1});
        assert(isequal(p.U(:,:,1:start-1),c.U(:,:,1:start-1)))
        assert(isequal(r.U(:,:,1:start-1),c.U(:,:,1:start-1)))
        assert(all(p.U(:,2,start)==1) && isequal(p.U(:,[1 3],start),c.U(:,[1 3],start)))
        assert(isequal(r.U(:,2,start),min(1,c.U(:,2,start)+2/spec.T)))
        row = summaryRow(out,seed,'spike',method{1});
        assert(abs(row.meanDeviation-mean(abs(p.X-c.X),'all'))<1e-12)
        % priority follows xApp 1, so a fault in xApp 2 cannot move it.
        assert((row.meanDeviation==0)==strcmp(method{1},'priority'))
        assert(abs(row.peakDeviation-max(sum(abs(p.X-c.X),1))/4)<1e-12)
        assert(isnan(summaryRow(out,seed,'clean',method{1}).meanDeviation))
    end
    % Same trace and start, so both methods are offered the same proposals.
    a = findCase(saved,seed,'clean','priority');
    b = findCase(saved,seed,'clean','kkt');
    assert(max(abs(a.U(:,:,1)-b.U(:,:,1)),[],'all')<1e-12)
end
assert(numel(unique(out.rows.run_id))==numel(spec.seeds)*2*3)
assert(all(ismember(out.rows.run_id,string({saved.cases.run_id}))))
assert(isequal(out.summary.Properties.VariableNames, ...
    [{'run_id','M','K','T','faultyWeight','seed','scenario','load','method','status'}, ...
    metricNames(),{'stepDeviation','qpKktMaxDiff','cleanFallbackCount'}]))
r = out.summary;
assert(all(r.M==1 & r.K==3 & r.T==spec.T & r.faultyWeight==.35 & r.status=="ok"))
end

function testHiddenClean()
% A clean run needed only for pairing is not reported, and changes nothing.
spec = baseSpec();
spec.seeds = 1;
spec.scenarios = {'clean','spike'};
both = run_batch(spec);
spec.scenarios = {'spike'};
[alone,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
assert(height(alone.summary)==2 && all(alone.summary.scenario=="spike"))
assert(all(alone.rows.scenario=="spike") && height(alone.rows)==2*spec.T)
assert(numel(saved.cases)==4)
ref = both.summary(both.summary.scenario=="spike",:);
assert(isequal(alone.summary.meanDeviation,ref.meanDeviation))
assert(isequal(alone.summary.meanDeviation>0,[false;true]))
end

function testFiles()
spec = baseSpec();
spec.scenarios = {'spike','drift'};
spec.seeds = 1;
[out,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
names = {'runs.csv','summary.csv','failures.csv','faults.csv','runs.mat'};
assert(isequal(sort(out.files(:)),sort(fullfile(folder,names(:)))))
assert(all(cellfun(@(f) exist(f,'file')==2,out.files)))
runs = readtable(fullfile(folder,'runs.csv'),'TextType','string');
assert(height(runs)==height(out.rows) && isequal(runs.run_id,out.rows.run_id))
assert(isequal(runs.Properties.VariableNames,out.rows.Properties.VariableNames))
assert(height(readtable(fullfile(folder,'summary.csv')))==height(out.summary))
text = strtrim(fileread(fullfile(folder,'failures.csv')));
assert(strcmp(text,'run_id,message'))               % header only when none

% One record per spike step, one per drift step from the start on.
faults = readtable(fullfile(folder,'faults.csv'),'TextType','string','Delimiter',',');
assert(isequal(faults.Properties.VariableNames,{'run_id','t','xapp','value'}))
assert(height(faults)==2*(1+spec.T-2) && all(faults.xapp==2))
for i = 1:height(faults)
    c = saved.cases(string({saved.cases.run_id})==faults.run_id(i));
    assert(max(abs(str2num(faults.value(i))-c.U(:,2,faults.t(i))))<1e-12) %#ok<ST2NM>
end
assert(isequal(saved.matlabVersion,version) && ~isempty(saved.toolboxes))
assert(saved.cfg.T==spec.T && isfield(saved,'w') && isfield(saved,'u0'))
end

function testDemand()
spec = baseSpec();
spec.scenarios = {'demand'};
spec.seeds = 1;
[out,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
[cfg,~,~] = default_config(1,3,spec.T);
cfg.radio.scenario = 'step';
assert(numel(saved.traces)==1 && isequal(saved.traces.trace,make_trace(cfg,1)))
assert(numel(saved.cases)==2)                       % no clean run is needed
for method = spec.methods
    c = findCase(saved,1,'demand',method{1});
    row = summaryRow(out,1,'demand',method{1});
    ref = summarize_runs(fakeRes(c.X),[],100,4);    % floor(6/2)+1
    assert(isequaln(row.responseSteps,ref.responseSteps))
end
assert(any(isfinite(out.summary.responseSteps)))
assert(all(isnan(out.summary.meanDeviation)))
% A step index given through spec.radio moves both the trace and the count.
spec.radio.stepIndex = 2;
[out,saved,moved] = runSaved(spec);
removeMoved = onCleanup(@() rmdir(moved,'s'));
cfg.radio.stepIndex = 2;
assert(isequal(saved.traces.trace,make_trace(cfg,1)))
for method = spec.methods
    c = findCase(saved,1,'demand',method{1});
    ref = summarize_runs(fakeRes(c.X),[],100,2);
    assert(isequaln(summaryRow(out,1,'demand',method{1}).responseSteps,ref.responseSteps))
end
end

function testLoad()
spec = baseSpec();
spec.seeds = 1;
[base,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
assert(all(base.summary.load=="congestion"))     % the default
spec.load = 'light';
[light,savedLight,lightFolder] = runSaved(spec);
removeLight = onCleanup(@() rmdir(lightFolder,'s'));
assert(all(light.summary.load=="light"))
a = savedLight.traces.trace;
b = saved.traces.trace;
assert(isequal([a.gain],[b.gain]))
assert(max(abs([a.demand_bps]./[b.demand_bps]-.25/3),[],'all')<1e-12)
assert(isempty(intersect(light.rows.run_id,base.rows.run_id)))
assert(isequal(light.summary.run_id,unique(light.rows.run_id,'stable')))
assert(isequal(light.rows.Properties.VariableNames,base.rows.Properties.VariableNames))
% The demand scenario is the step trace whatever the load.
spec.scenarios = {'demand'};
out = run_batch(spec);
assert(all(out.summary.load=="step"))
for bad = {'heavy',3}
    spec.load = bad{1};
    assertError(@() run_batch(spec),'core:UnknownLoad')
end
end

function testLightSpike()
% The load reaches a fault scenario: label, trace and deviation.
spec = baseSpec();
spec.seeds = 1;
spec.methods = {'kkt'};
spec.scenarios = {'spike'};
congestion = run_batch(spec);
spec.load = 'light';
[light,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
[cfg,~,~] = default_config(1,3,spec.T);
cfg.radio.scenario = 'light';
assert(light.summary.load=="light")
assert(isequal(saved.traces.trace,make_trace(cfg,1)))
assert(isfinite(light.summary.meanDeviation))
assert(abs(light.summary.meanDeviation-congestion.summary.meanDeviation)>1e-6)
end

function testStepSensitivity()
% At weight .5 the LP optimum is a tie and the tie rule remembers the faulted
% action; from the clean run's history only the faulted step itself deviates.
spec = baseSpec();
spec.T = 40;
spec.seeds = 1;
spec.methods = {'lp','kkt'};
spec.scenarios = {'clean','spike','demand'};
spec.faultyWeight = .5;
off = run_batch(spec);
assert(all(isnan(off.summary.stepDeviation)))
spec.stepSensitivity = true;
[on,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
lp = summaryRow(on,1,'spike','lp');
kkt = summaryRow(on,1,'spike','kkt');
assert(lp.stepDeviation>0 && lp.stepDeviation<.2*lp.meanDeviation)
assert(kkt.meanDeviation>0 && abs(kkt.stepDeviation-kkt.meanDeviation)<1e-9)
assert(all(isnan(on.summary.stepDeviation(on.summary.scenario~="spike"))))
% The extra runs are not cases and change nothing else.
assert(isequal(on.rows.run_id,off.rows.run_id) && isequal(on.rows.Jabs,off.rows.Jabs))
assert(isequal(on.summary.meanDeviation(3:4),off.summary.meanDeviation(3:4)))
assert(numel(saved.cases)==6)
end

function testQpKktDiff()
spec = baseSpec();
spec.methods = {'priority','qp','kkt'};
spec.scenarios = {'spike'};
[out,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
for seed = spec.seeds
    gap = findCase(saved,seed,'spike','qp').X - findCase(saved,seed,'spike','kkt').X;
    for method = {'qp','kkt'}
        assert(summaryRow(out,seed,'spike',method{1}).qpKktMaxDiff==max(abs(gap),[],'all'))
    end
    assert(isnan(summaryRow(out,seed,'spike','priority').qpKktMaxDiff))
end
assert(max(out.summary.qpKktMaxDiff)<1e-5)
% Without quadprog the qp case has no steps to compare.
old = path;
restore = onCleanup(@() path(old));
while exist('quadprog','file'), rmpath(fileparts(which('quadprog'))); end
assert(all(isnan(run_batch(spec).summary.qpKktMaxDiff)))
spec.methods = {'priority','kkt'};
assert(all(isnan(run_batch(spec).summary.qpKktMaxDiff)))
end

function testFailingSolver()
% A stand-in for solve_kkt that counts its calls and always throws.
stub = tempname;
mkdir(stub);
file = fopen(fullfile(stub,'solve_kkt.m'),'w');
fprintf(file,['function sol = solve_kkt(varargin)\n' ...
    'setappdata(0,''stubCalls'',getappdata(0,''stubCalls'')+1)\n' ...
    'error(''stub:Fail'',''always fails'')\nend\n']);
fclose(file);
old = path;
restore = onCleanup(@() removeStub(old,stub));
addpath(stub);
setappdata(0,'stubCalls',0)

spec = baseSpec();
spec.T = 60;
spec.seeds = 1;
spec.methods = {'kkt'};
spec.scenarios = {'clean','spike'};
spec.stepSensitivity = true;
[out,~,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
% 50 warm-up steps, then the clean, spike and single-step runs.
assert(getappdata(0,'stubCalls')==50+3*60)
assert(isequaln(out.summary.cleanFallbackCount,[NaN;60]))
assert(isequal(out.summary.fallbackCount,[60;60]))
failures = readtable(fullfile(folder,'failures.csv'),'TextType','string','Delimiter',',');
assert(height(failures)==3*60 && numel(unique(failures.run_id))==3)
extra = setdiff(failures.run_id,out.summary.run_id);
assert(isequal(extra,out.summary.run_id(2)+"_step"))
end

function removeStub(oldPath,folder)
path(oldPath);
rmdir(folder,'s');
rmappdata(0,'stubCalls');
end

function testOutDir()
spec = baseSpec();
spec.seeds = 1;
spec.outDir = "";
here = dir;
out = run_batch(spec);
assert(isempty(out.files) && isequal({here.name},{dir().name}))
file = tempname;
fclose(fopen(file,'w'));
remove = onCleanup(@() delete(file));
spec.methods = {'median'};          % would fail as soon as anything ran
for bad = {5,{'x'},["a","b"],file}
    spec.outDir = bad{1};
    assertError(@() run_batch(spec),'core:InvalidOutDir')
end
end

function testCellShapes()
spec = baseSpec();
spec.seeds = 1;
spec.scenarios = {'spike','demand'};
a = run_batch(spec);
spec.scenarios = spec.scenarios.';
spec.methods = spec.methods.';
b = run_batch(spec);
assert(isequal(a.summary.run_id,b.summary.run_id))
end

function testInvalidSpec()
spec = baseSpec();
spec.seeds = 1;
for value = {0,1,-.1,1.5,NaN,[.2 .3],'a'}
    bad = spec; bad.faultyWeight = value{1};
    assertError(@() run_batch(bad),'core:InvalidSpec')
end
one = spec; one.K = 1;
bad = one; bad.faultyWeight = .5;
assertError(@() run_batch(bad),'core:InvalidSpec')
for scenario = {'spike','drift'}
    bad = one; bad.scenarios = scenario;
    assertError(@() run_batch(bad),'core:InvalidSpec')
end
one.scenarios = {'clean','demand'};
assert(all(isnan(run_batch(one).summary.faultyWeight)))
bad = spec; bad.radio.scenario = 'light';
assertError(@() run_batch(bad),'core:InvalidSpec')
bad = spec; bad.scenarios = {'burst'};
assertError(@() run_batch(bad),'core:UnknownScenario')
end

function testStepIndex()
spec = baseSpec();
spec.seeds = 1;
spec.scenarios = {'demand'};
[~,saved,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
assert(saved.cfg.radio.stepIndex==4)                % floor(6/2)+1
spec.radio.stepIndex = 2;
[~,saved,moved] = runSaved(spec);
removeMoved = onCleanup(@() rmdir(moved,'s'));
assert(saved.cfg.radio.stepIndex==2)
end

function testWeights()
spec = baseSpec();
spec.seeds = 1;
spec.scenarios = {'spike'};
spec.faultyWeight = .5;
here = dir;
out = run_batch(spec);                              % empty outDir writes nothing
assert(isempty(out.files) && isequal({here.name},{dir().name}))
assert(all(out.rows.faultyWeight==.5) && all(out.summary.faultyWeight==.5))
spec.faultyWeight = [];
ref = run_batch(spec);
assert(all(ref.rows.faultyWeight==.35))
assert(isempty(intersect(out.rows.run_id,ref.rows.run_id)))
% Even the default value of xApp 2 is a different split when swept.
spec.faultyWeight = .35;
swept = run_batch(spec);
assert(isempty(intersect(swept.rows.run_id,ref.rows.run_id)))
assert(~isequal(swept.rows.Jsq,ref.rows.Jsq))
end

function testZeroDemand()
spec = baseSpec();
spec.scenarios = {'clean'};
spec.radio.baseDemand_bps = zeros(2,1);
out = run_batch(spec);
assert(all(out.summary.status=="ok") && all(out.summary.nanCount>0))
assert(all(isnan(out.summary.demandSatisfaction) & isnan(out.summary.jain)))
assert(all(out.summary.bitsPerJ==0))
end

function testRepeatable()
spec = baseSpec();
spec.scenarios = {'clean','spike','drift','demand'};
a = run_batch(spec);
b = run_batch(spec);
assert(isequaln(removevars(a.rows,'runtime_ms'),removevars(b.rows,'runtime_ms')))
timing = {'medianMs','p95Ms','p99Ms','missedFraction','loopMedianMs'};
assert(isequaln(removevars(a.summary,timing),removevars(b.summary,timing)))
assert(height(a.summary)==2*2*4)
end

function testMockBlocked()
spec = baseSpec();
spec.mock = true;
spec.outDir = tempname;
try
    run_batch(spec);
catch err
    assert(strcmp(err.identifier,'core:MockExport'),err.message)
    assert(~exist(spec.outDir,'file'))
    return
end
error('test_A5_batch:NoError','Expected core:MockExport.')
end

function testUnavailable()
spec = baseSpec();
spec.seeds = 1;
spec.methods = {'lp','kkt'};
spec.scenarios = {'spike'};
old = path;
restore = onCleanup(@() path(old));
while exist('linprog','file'), rmpath(fileparts(which('linprog'))); end
[out,~,folder] = runSaved(spec);
remove = onCleanup(@() rmdir(folder,'s'));
failures = readtable(fullfile(folder,'failures.csv'),'TextType','string','Delimiter',',');
% The unreported clean run failed too, and no failure is left out.
assert(height(failures)==2 && all(contains(failures.message,'linprog not found')))
assert(isequal(sort(failures.run_id), ...
    ["M1_K3_T6_wdef_congestion_clean_lp_s1"; ...
    "M1_K3_T6_wdef_congestion_spike_lp_s1"]))
s = out.summary;
assert(isequal(s.method,["lp";"kkt"]) && isequal(s.status,["unavailable";"ok"]))
assert(all(isnan(s{1,metricNames()})) && isfinite(s.meanDeviation(2)))
assert(all(out.rows.method=="kkt") && height(out.rows)==spec.T)
end

function assertError(fn,id)
try
    fn();
catch err
    assert(strcmp(err.identifier,id),'Expected %s, got %s: %s',id,err.identifier,err.message)
    return
end
error('test_A5_batch:NoError','Expected error %s, none raised.',id)
end

function names = metricNames()
names = {'meanDeviation','peakDeviation','TV','medianMs','p95Ms','p99Ms', ...
    'missedFraction','loopMedianMs','fallbackCount','nanCount','bitsPerJ', ...
    'responseSteps','servedMean_bps','demandSatisfaction','jain', ...
    'maxViolation','meanJabs','meanJsq','incompleteCount'};
end

function spec = baseSpec()
spec = struct('M',1,'K',3,'T',6,'seeds',[1 2],'methods',{{'priority','kkt'}}, ...
    'scenarios',{{'clean'}},'faultyWeight',[],'outDir','');
end

function res = fakeRes(X)
T = size(X,2);
rows = table(zeros(T,1),false(T,1),ones(T,1),ones(T,1),zeros(T,1),ones(T,1),ones(T,1), ...
    'VariableNames',{'runtime_ms','fallback','served_bps_total','energy_J', ...
    'maxViolation','Jabs','Jsq'});
kpi = table(ones(T,1),ones(T,1),ones(T,1), ...
    'VariableNames',{'demandSatisfaction','bitsPerJ','jain'});
res = struct('X',X,'rows',rows,'kpi',kpi,'loop_ms',ones(T,1), ...
    'tieIncomplete',false(T,1));
end

function [out,saved,folder] = runSaved(spec)
folder = tempname;
spec.outDir = folder;
out = run_batch(spec);
saved = load(fullfile(folder,'runs.mat'));
end

function c = findCase(saved,seed,scenario,method)
hit = [saved.cases.seed]==seed & strcmp({saved.cases.scenario},scenario) ...
    & strcmp({saved.cases.method},method);
assert(nnz(hit)==1)
c = saved.cases(hit);
end

function row = summaryRow(out,seed,scenario,method)
s = out.summary;
row = s(s.seed==seed & s.scenario==scenario & s.method==method,:);
assert(height(row)==1)
end
