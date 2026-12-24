function test_A6_main()
% TEST_A6_MAIN  One-command entry point and figures (Task 6).

root = fileparts(fileparts(mfilename('fullpath')));
oldPath = path;
oldFolder = pwd;
restore = onCleanup(@() cleanup(oldPath,oldFolder));

testSingle(root);
testUnknown();
path(oldPath);
addpath(root,fullfile(root,'core'),fullfile(root,'results','A'));
testPlot(fullfile(root,'lp'),fullfile(root,'qp'),fullfile(root,'radio'));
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
    's_slice1','s_slice2','cost','Jabs','Jsq','runtime_ms','maxViolation', ...
    'served_bps_total','energy_J','bitsPerJ'}))
assert(isequal(t.method,["priority";"average";"lp";"qp";"kkt"]))
expected = [1 .2 .8 .2; 8/15 .4 17/30 11/30; .4 .2 .5 .3; ...
    .57 .35 .595 .335; .57 .35 .595 .335];
assert(max(abs(t{:,2:5}-expected),[],'all') < 1e-6,'action values differ from the guide')
assert(all(abs(t.cost(4:5)-.25135) < 1e-6) && all(abs(t.Jsq(4:5)-.25135) < 1e-6))
assert(abs(t.cost(3)-t.Jabs(3)) < 1e-9)     % the LP cost is its L1 disagreement
assert(all(t.maxViolation <= 1e-8) && all(t.runtime_ms >= 0))
assert(all(t.served_bps_total > 0 & t.energy_J > 0 & t.bitsPerJ > 0))
end

function testUnknown()
assertError(@() main('quick'),'main:UnknownMode')
assertError(@() main('full','base2'),'main:UnknownPart')
assertError(@() main('pilot','base1'),'main:UnknownPart')
end

function testPlot(varargin)
addpath(varargin{:});
folder = tempname;
mkdir(folder);
remove = onCleanup(@() rmdir(folder,'s'));
spec = struct('M',1,'K',3,'T',10,'seeds',1:2, ...
    'methods',{{'priority','average','lp','qp','kkt'}}, ...
    'scenarios',{{'clean','spike','demand'}},'outDir',fullfile(folder,'M1K3'));
writeCsvOnly(spec);

% Without scaling or weights folders: two figures from the CSVs alone.
out = plot_A(folder);
assertPngs(folder,{'comparison.png','runtime.png'});
assert(strcmp(out.timingSource,'other') && numel(out.files)==2)

% Weights and scaling folders add the third figure and supply the timings.
spec.scenarios = {'spike'};
spec.faultyWeight = .5;
spec.outDir = fullfile(folder,'weights','w0.5');
writeCsvOnly(spec);
spec = rmfield(spec,'faultyWeight');
spec.scenarios = {'clean'};
spec.outDir = fullfile(folder,'scaling','M1K3');
writeCsvOnly(spec);
out = plot_A(folder);
assertPngs(folder,{'comparison.png','runtime.png','weights.png'});
assert(strcmp(out.timingSource,'scaling') && numel(out.files)==3)

assertError(@() plot_A(fullfile(folder,'nothing')),'plot_A:NoData')
end

function writeCsvOnly(spec)
out = run_batch(spec);
isSummary = endsWith(out.files,'summary.csv');
delete(out.files{~isSummary});
end

function assertPngs(folder,names)
found = dir(fullfile(folder,'*.png'));
assert(isequal(sort({found.name}),names))
assert(all([found.bytes] > 1e4))
pixel = imread(fullfile(folder,names{1}));
assert(all(pixel(1,1,:)==255,'all'),'figure background must be white')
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
