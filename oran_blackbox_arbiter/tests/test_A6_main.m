function test_A6_main()
% TEST_A6_MAIN  One-command entry point and figures (Task 6).

root = fileparts(fileparts(mfilename('fullpath')));
oldPath = path;
oldFolder = pwd;
restore = onCleanup(@() cleanup(oldPath,oldFolder));

testSingle(root);
testUnknown();
testFullGrid();
path(oldPath);
addpath(root,fullfile(root,'core'),fullfile(root,'results','A'));
testPlot(fullfile(root,'lp'),fullfile(root,'qp'),fullfile(root,'radio'));
testFullPlot();
disp('test_A6_main passed')
end

function cleanup(oldPath,oldFolder)
path(oldPath);
cd(oldFolder);
end

function testSingle(root)
% main works from another folder with only its own folder on the path.
csv = fullfile(root,'results','A','single','summary.csv');
if exist(csv,'file'), delete(csv); end
for name = {'core','lp','qp','radio','tests',fullfile('results','A')}
    folder = fullfile(root,name{1});
    if contains([path pathsep],[folder pathsep]), rmpath(folder); end
end
addpath(root);
cd(tempdir);
before = path;
main();                     % the default mode is 'single'
assert(isequal(path,before),'main must restore the path of its caller')

t = readtable(csv,'TextType','string');
assert(isequal(t.Properties.VariableNames,{'method','p_slice1','p_slice2', ...
    's_slice1','s_slice2','cost','Jabs','Jsq','runtimeMedian_ms', ...
    'maxViolation','served_bps_total','energy_J','bitsPerJ'}))
assert(isequal(t.method,["priority";"average";"lp";"qp";"kkt"]))
expected = [1 .2 .8 .2; 8/15 .4 17/30 11/30; .4 .2 .5 .3; ...
    .57 .35 .595 .335; .57 .35 .595 .335];
assert(max(abs(t{:,2:5}-expected),[],'all') < 1e-6,'action values differ from the guide')
assert(all(abs(t.cost(4:5)-.25135) < 1e-6) && all(abs(t.Jsq(4:5)-.25135) < 1e-6))
assert(abs(t.cost(3)-t.Jabs(3)) < 1e-9)     % the LP cost is its L1 disagreement
assert(all(t.maxViolation <= 1e-8) && all(t.runtimeMedian_ms > 0))
assert(all(t.served_bps_total > 0 & t.energy_J > 0 & t.bitsPerJ > 0))
end

function testUnknown()
assertError(@() main('quick'),'main:UnknownMode')
assertError(@() main('full','base2'),'main:UnknownPart')
assertError(@() main('full',''),'main:UnknownPart')
assertError(@() main('pilot','base1'),'main:UnknownPart')
end

function testFullGrid()
jobs = main('jobs');        % the job list of 'full'; runs nothing
parts = {jobs.part};
assert(isequal(unique(parts,'stable'), ...
    {'base1','base3','light1','light3','weights','scaling'}))
folders = {jobs.folder};
assert(numel(unique(folders)) == numel(folders),'folders must be unique')

all4 = {'clean','spike','drift','demand'};
expected = {'base1',1,'congestion',all4; 'base3',3,'congestion',all4; ...
    'light1',1,'light',all4(1:3); 'light3',3,'light',all4(1:3)};
for i = 1:size(expected,1)
    j = jobs(strcmp(parts,expected{i,1}));
    assert(isscalar(j) && j.M == expected{i,2} && j.K == 3 && j.T == 1000)
    assert(isequal(j.seeds,1:30) && strcmp(j.load,expected{i,3}))
    assert(isequal(j.scenarios,expected{i,4}) && isempty(j.weight))
end

j = jobs(strcmp(parts,'weights'));
assert(numel(j) == 12 && all([j.M] == 1 & [j.K] == 3 & [j.T] == 100))
assert(all(arrayfun(@(x) isequal(x.seeds,1:10) && isequal(x.scenarios,{'spike'}),j)))
for load = {'light','congestion'}
    assert(isequal(sort([j(strcmp({j.load},load{1})).weight]),[.1 .3 .49 .5 .51 .7]))
end

j = jobs(strcmp(parts,'scaling'));
assert(isequal(sortrows([[j.M].' [j.K].']),[1 3;1 5;1 10;1 15;3 3;3 5;3 10;3 15]))
assert(all(arrayfun(@(x) x.T == 1000 && isequal(x.seeds,1:3) ...
    && isequal(x.scenarios,{'clean'}) && strcmp(x.load,'congestion'),j)))

% Only the weight sweep adds the single-step runs.
assert(isequal([jobs.stepSensitivity],strcmp(parts,'weights')))
end

function testPlot(varargin)
addpath(varargin{:});
folder = tempname;
mkdir(folder);
remove = onCleanup(@() rmdir(folder,'s'));

% One small real batch per load; the other folders are edited copies of it.
spec = struct('M',1,'K',3,'T',8,'seeds',1:2, ...
    'methods',{{'priority','average','lp','qp','kkt'}}, ...
    'scenarios',{{'clean','spike','demand'}},'outDir',fullfile(folder,'base','M1K3'));
base = writeBatch(spec);

% Base data only: runtime and one comparison figure per problem size.
out = plot_A(folder);
assertPngs(folder,out,{'comparison_M1K3.png','runtime.png'});
assert(strcmp(out.timingSource,'other'))
assert(all(contains(string(out.notes),"No failures or fallbacks")))

spec.scenarios = {'clean','spike'};
spec.load = 'light';
spec.outDir = fullfile(folder,'light','M1K3');
light = writeBatch(spec);
assert(all(light.load == "light"))
assert(contains(out.subtitles{2},"T = 8 steps, 2 seeds") && contains(out.subtitles{2},"1/T"))

% A response that differs needs its panel although light has no demand runs.
changed = base;
demand = find(changed.scenario == "demand");
changed.responseSteps(demand(1)) = 7;
writetable(changed,fullfile(folder,'base','M1K3','summary.csv'));
out = plot_A(folder);
assertPngs(folder,out,{'comparison_M1K3.png','runtime.png'});

% A fallback, a stopped case and an unavailable method must all be named.
lp = base.method == "lp";
base.status(lp) = "unavailable";
base{lp,{'meanDeviation','peakDeviation','TV','medianMs','p95Ms','p99Ms', ...
    'bitsPerJ','responseSteps','servedMean_bps','fallbackCount'}} = NaN;
for scenario = ["clean","spike"]   % one such case in each scenario
    in = base.scenario == scenario;
    base.fallbackCount(find(in & base.method == "qp",1)) = 3;
    base.status(find(in & base.method == "kkt",1)) = "stopped";
end
% A seed that never settles also needs the response panel.
% Fallbacks of a paired clean run and solves stopped early are named as well.
spike = base.scenario == "spike" & base.method == "priority";
base.cleanFallbackCount(find(spike,1)) = 2;
base.incompleteCount(find(spike,1,'last')) = 1;
base.stepDeviation(base.scenario == "spike" & ~lp) = .01;
never = find(base.scenario == "demand" & base.method == "average",1);
base.responseSteps(never) = NaN;
writetable(base,fullfile(folder,'base','M1K3','summary.csv'));
for load = ["light","congestion"]
    for weight = [.3 .7]
        t = base(base.scenario == "spike",:);
        t.load(:) = load;
        t.faultyWeight(:) = weight;
        writeCopy(t,folder,'weights',sprintf('%s_w%g',load,weight));
    end
end
t = base(base.scenario == "clean",:);
writeCopy(t,folder,'scaling','M1K3');

out = plot_A(folder);
assertPngs(folder,out,{'comparison_M1K3.png','runtime.png','weights.png'});
assert(strcmp(out.timingSource,'scaling'))
assert(contains(string(out.notes{2}), ...
    "average: responseSteps missing in 1 case (left out; demand)"),out.notes{2})
% runtime reads scaling (clean), comparison all base rows, weights four spike copies.
fallbackText = [ ...
    "3 fallback steps in 1 case (kept in the means; congestion clean)", ...
    "6 fallback steps in 2 cases (kept in the means; congestion clean 1, congestion spike 1)", ...
    "12 fallback steps in 4 cases (kept in the means; light spike 2, congestion spike 2)"];
stoppedText = ["1 case stopped (left out; congestion clean)", ...
    "2 cases stopped (left out; congestion clean 1, congestion spike 1)", ...
    "4 cases stopped (left out; light spike 2, congestion spike 2)"];
for i = 2:3     % the scaling rows are clean runs
    assert(contains(out.notes{i},"in the paired clean run of") ...
        && contains(out.notes{i},"stopped early in"),out.notes{i})
end
assert(contains(out.notes{2},"priority: 2 fallback steps in the paired clean run of 1 case " + ...
    "(kept in the means; congestion spike), 1 solve stopped early in 1 case " + ...
    "(kept in the means; congestion spike)"),out.notes{2})
assert(contains(out.subtitles{3},"T = 8 steps, 2 seeds") && contains(out.subtitles{3},"1/T"))
assert(contains(out.subtitles{3},"Single step:"))
for i = 1:numel(out.files)
    note = string(out.notes{i});
    assert(contains(note,"lp:") && contains(note,"unavailable"),note)
    assert(contains(note,"qp: " + fallbackText(i)),note)
    assert(contains(note,"kkt: " + stoppedText(i)),note)
    assert(~contains(note,"No failures"),note)
    assert(all(out.used{i}.status == "ok"),'only ok cases enter the means')
    assert(height(out.used{i}) > 0)
end

assertError(@() plot_A(fullfile(folder,'nothing')),'plot_A:NoData')
end

function testFullPlot()
% Doctored summaries of every job: main draws them only when all are complete.
folder = tempname;
remove = onCleanup(@() rmdir(folder,'s'));
jobs = main('jobs');
spec = struct('M',1,'K',3,'T',2,'seeds',1,'methods',{{'kkt'}}, ...
    'scenarios',{{'clean'}},'outDir','');
template = run_batch(spec).summary;
for job = jobs
    writeCopy(jobSummary(job,template),folder,job.folder);
end
file = @(i) fullfile(folder,jobs(i).folder,'summary.csv');

t = jobSummary(jobs(1),template);
writetable(t(2:end,:),file(1));                     % a case is missing
t = jobSummary(jobs(2),template);
writetable(t([1 1:end],:),file(2));                 % a case is there twice
changes = {3,'load',"congestion"; 4,'M',1; 5,'faultyWeight',.35; 6,'T',50; 7,'K',5};
for c = 1:size(changes,1)
    [i,name,value] = changes{c,:};
    t = jobSummary(jobs(i),template);
    t.(name)(:) = value;
    writetable(t,file(i));
end
delete(file(8));
writetable(removevars(jobSummary(jobs(9),template),'stepDeviation'),file(9));  % old format
try
    main('full','plot',folder);
    error('test_A6_main:NoError','Expected core:IncompleteResults.')
catch err
    assert(strcmp(err.identifier,'core:IncompleteResults'),err.message)
end
for i = 1:numel(jobs)
    assert(contains(err.message,jobs(i).folder + ":") == (i <= 9),err.message)
end
assert(isempty(dir(fullfile(folder,'*.png'))))

for i = 1:9
    writetable(jobSummary(jobs(i),template),file(i));
end
main('full','plot',folder);
assert(numel(dir(fullfile(folder,'*.png'))) == 4)
end

function t = jobSummary(job,template)
% The summary.csv a job would leave, with the metrics of one template row.
names = ["priority","average","lp","qp","kkt"];
[s,c,m] = ndgrid(1:numel(job.seeds),1:numel(job.scenarios),1:numel(names));
t = template(ones(numel(s),1),:);
t.seed = reshape(job.seeds(s),[],1);
t.scenario = reshape(string(job.scenarios(c)),[],1);
t.method = reshape(names(m),[],1);
t.load(:) = job.load;
t.load(t.scenario == "demand") = "step";
t.M(:) = job.M;
t.K(:) = job.K;
t.T(:) = job.T;
[~,w] = default_config(job.M,job.K,job.T);
t.faultyWeight(:) = w(2);
if ~isempty(job.weight)
    t.faultyWeight(:) = job.weight;
end
end

function summary = writeBatch(spec)
% Run a batch and keep only its summary.csv, which is returned as read.
out = run_batch(spec);
isSummary = endsWith(out.files,'summary.csv');
delete(out.files{~isSummary});
summary = readtable(out.files{isSummary},'TextType','string','Delimiter',',');
end

function writeCopy(t,varargin)
folder = fullfile(varargin{:});
mkdir(folder);
writetable(t,fullfile(folder,'summary.csv'));
end

function assertPngs(folder,out,names)
found = dir(fullfile(folder,'*.png'));
assert(isequal(sort({found.name}),sort(names)))
assert(numel(out.files) == numel(names) && numel(out.notes) == numel(names))
for i = 1:numel(found)
    assert(found(i).bytes > 1e4)
    pixel = imread(fullfile(folder,found(i).name));
    assert(all(pixel([1 end],[1 end],:) == 255,'all'), ...
        '%s: background must be white',found(i).name)
end
end

function assertError(fn,id)
try
    fn();
catch err
    assert(strcmp(err.identifier,id),'Expected %s, got %s: %s',id,err.identifier,err.message)
    return
end
error('test_A6_main:NoError','Expected error %s, none raised.',id)
end
