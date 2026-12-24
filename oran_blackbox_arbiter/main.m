function jobs = main(mode,part,folder)
% MAIN  Run Member A's experiments with one command.
%   Run it from the oran_blackbox_arbiter folder: another main.m may be on
%   the MATLAB path.
%   main() or main('single') applies all five methods to the reference case,
%   prints the comparison table and writes results/A/single/summary.csv.
%   main('pilot') runs a short batch (M 1 and 3, K=3, T=100, 3 seeds, both
%   traffic loads), draws its figures and prints the projected time of 'full'.
%   main('full') runs base1, base3, light1, light3, weights and scaling in
%   that order, then draws the figures of results/A/full. main('full',part)
%   runs one of those alone and does not plot, so untimed parts can run as
%   separate MATLAB processes; main('full','plot') draws the figures
%   afterwards. Nothing is drawn while a run is missing or was made with other
%   settings (core:IncompleteResults). The timings of 'scaling' are the ones
%   to publish: run it with nothing else running.
%   main('full',part,folder) uses folder instead of results/A/full.
%   jobs = main('jobs') only returns the list of runs of 'full'.
%   Errors main:UnknownMode, main:UnknownPart and core:IncompleteResults.

    if nargin < 1
        mode = 'single';
    end
    if ~any(strcmp(mode,{'single','pilot','full','jobs'}))
        error('main:UnknownMode','Mode must be ''single'', ''pilot'' or ''full''.');
    end
    parts = unique({fullJobs().part},'stable');
    if nargin > 1
        known = [parts, {'plot'}];
        if ~strcmp(mode,'full') || ~any(strcmp(part,known))
            error('main:UnknownPart', ...
                'A part is one of %s, and only for mode ''full''.',strjoin(known,', '));
        end
        parts = {char(part)};
    end
    if strcmp(mode,'jobs')
        jobs = fullJobs();
        return
    end

    root = fileparts(mfilename('fullpath'));
    oldPath = path;
    restore = onCleanup(@() path(oldPath));
    addpath(fullfile(root,'core'),fullfile(root,'lp'),fullfile(root,'qp'), ...
        fullfile(root,'radio'),fullfile(root,'tests'),fullfile(root,'results','A'));
    results = fullfile(root,'results','A');

    switch mode
        case 'single'
            runSingle(fullfile(results,'single'));
        case 'pilot'
            runPilot(fullfile(results,'pilot'));
        case 'full'
            if nargin < 3
                folder = fullfile(results,'full');
            end
            list = fullJobs();
            for p = 1:numel(parts)
                for job = list(strcmp({list.part},parts{p}))
                    runJob(job,folder);
                end
            end
            if nargin < 2 || strcmp(part,'plot')
                checkResults(list,folder);
                plot_A(folder);
            end
    end
end

function names = methodNames()
    names = {'priority','average','lp','qp','kkt'};
end

function runSingle(outDir)
% The fixed proposals of the guide's reference case, without the step loop.
    [cfg,U_prop,w,u_prev,obs] = reference_case();
    names = methodNames();
    solvers = struct('lp',@solve_lp,'qp',@solve_qp,'kkt',@solve_kkt);
    rows = cell(numel(names),1);
    for m = 1:numel(names)
        name = names{m};
        if isfield(solvers,name)
            solve = solvers.(name);
        else
            solve = @(U,w,v,c) run_baseline(name,U,w,v,c);
        end
        solve(U_prop,w,u_prev,cfg);     % untimed: the first call loads code
        runtimes = zeros(30,1);
        for r = 1:numel(runtimes)
            sol = solve(U_prop,w,u_prev,cfg);
            runtimes(r) = sol.runtime_ms;
        end
        x = sol.action;
        [ok,maxViolation] = check_action(x,cfg.con,cfg.tol);
        row = struct('method',string(name),'p_slice1',x(1),'p_slice2',x(2), ...
            's_slice1',x(3),'s_slice2',x(4),'cost',sol.objective, ...
            'Jabs',sum(abs(x-U_prop),1)*w,'Jsq',sum((x-U_prop).^2,1)*w, ...
            'runtimeMedian_ms',median(runtimes),'maxViolation',maxViolation, ...
            'served_bps_total',NaN,'energy_J',NaN,'bitsPerJ',NaN);
        if sol.feasible && ok
            kpi = evaluate_radio(to_physical(x,cfg),obs,cfg);
            row.served_bps_total = sum(kpi.served_bps);
            row.energy_J = kpi.energy_J;
            row.bitsPerJ = kpi.bitsPerJ;
        else
            fprintf('%s failed: %s\n',name,sol.info.message);
        end
        rows{m} = row;
    end
    comparison = struct2table(vertcat(rows{:}),'AsArray',true);
    disp(comparison)
    fprintf(['Actions are normalized. cost is each solver''s own objective: ' ...
        'Jabs for lp, Jsq for the others.\n']);
    if ~exist(outDir,'dir')
        mkdir(outDir);
    end
    writetable(comparison,fullfile(outDir,'summary.csv'));
end

function job = makeJob(part,folder,M,K,T,seeds,scenarios,load,weight)
% One run_batch call: one problem size, load and faulty weight ([] = default).
% Only the weight sweep adds the single-step runs: at weight .5 the closed loop
% mixes sensitivity with the memory of the LP's tie rule.
    job = struct('part',part,'folder',folder,'M',M,'K',K,'T',T,'seeds',seeds, ...
        'scenarios',{scenarios},'load',load,'weight',weight, ...
        'stepSensitivity',strcmp(part,'weights'));
end

function jobs = fullJobs()
    all4 = {'clean','spike','drift','demand'};
    faults = {'clean','spike','drift'};     % demand has its own load profile
    jobs = [ ...
        makeJob('base1',fullfile('base','M1K3'),1,3,1000,1:30,all4,'congestion',[]), ...
        makeJob('base3',fullfile('base','M3K3'),3,3,1000,1:30,all4,'congestion',[]), ...
        makeJob('light1',fullfile('light','M1K3'),1,3,1000,1:30,faults,'light',[]), ...
        makeJob('light3',fullfile('light','M3K3'),3,3,1000,1:30,faults,'light',[])];
    for load = {'light','congestion'}
        for weight = [.1 .3 .49 .5 .51 .7]
            jobs(end+1) = makeJob('weights', ...
                fullfile('weights',sprintf('%s_w%g',load{1},weight)), ...
                1,3,100,1:10,{'spike'},load{1},weight); %#ok<AGROW>
        end
    end
    for M = [1 3]
        for K = [3 5 10 15]
            jobs(end+1) = makeJob('scaling', ...
                fullfile('scaling',sprintf('M%dK%d',M,K)), ...
                M,K,1000,1:3,{'clean'},'congestion',[]); %#ok<AGROW>
        end
    end
end

function n = stepCount(job)
% Controller steps of one job, per method. run_batch adds the clean run that
% spike and drift are compared with, and with stepSensitivity one more run each.
    scenarios = job.scenarios;
    if any(ismember({'spike','drift'},scenarios))
        scenarios = union(scenarios,{'clean'});
    end
    nRuns = numel(scenarios);
    if job.stepSensitivity
        nRuns = nRuns + nnz(ismember({'spike','drift'},scenarios));
    end
    n = job.T*numel(job.seeds)*nRuns;
end

function out = runJob(job,folder)
    fprintf('Running %s (M=%d, K=%d, T=%d, %d seeds, %s) ...\n', ...
        job.folder,job.M,job.K,job.T,numel(job.seeds),job.load);
    spec = struct('M',job.M,'K',job.K,'T',job.T,'seeds',job.seeds, ...
        'methods',{methodNames()},'scenarios',{job.scenarios},'load',job.load, ...
        'faultyWeight',job.weight,'stepSensitivity',job.stepSensitivity, ...
        'outDir',fullfile(folder,job.folder));
    out = run_batch(spec);
    printFailures(out);
    % failures.csv also logs the paired clean and single-step runs that out
    % leaves out.
    logged = height(readtable(out.files{endsWith(out.files,'failures.csv')}, ...
        'Delimiter',',','TextType','string'));
    if logged > 0
        fprintf(['  %d messages in failures.csv (paired clean and single-step runs ' ...
            'included)\n'],logged);
    end
end

function checkResults(jobs,folder)
% Every job must have left a summary.csv with exactly its cases and settings.
    bad = strings(0,1);
    for job = jobs
        problem = summaryProblem(job,fullfile(folder,job.folder,'summary.csv'));
        if problem ~= ""
            bad(end+1) = job.folder + ": " + problem; %#ok<AGROW>
        end
    end
    if ~isempty(bad)
        error('core:IncompleteResults','Run these again before plotting %s:\n%s', ...
            folder,strjoin(bad,newline));
    end
end

function problem = summaryProblem(job,file)
% What is wrong with the summary of one job, "" when nothing is.
    problem = "";
    if ~isfile(file)
        problem = "no summary.csv";
        return
    end
    t = readtable(file,'TextType','string','Delimiter',',');
    needed = {'M','K','T','faultyWeight','seed','scenario','load','method', ...
        'stepDeviation','cleanFallbackCount','incompleteCount'};
    if ~all(ismember(needed,t.Properties.VariableNames))
        problem = "columns missing, written by an older version";
        return
    end

    expected = string(job.seeds(:)) + " " + string(job.scenarios);
    expected = expected(:) + " " + string(methodNames());
    found = string(t.seed) + " " + t.scenario + " " + t.method;
    if ~isequal(sort(found),sort(expected(:)))
        problem = "other seeds, scenarios or methods than expected";
        return
    end

    [~,w] = default_config(job.M,job.K,job.T);
    weight = w(2);      % xApp 2 is the faulted one
    if ~isempty(job.weight)
        weight = job.weight;
    end
    load = repmat(string(job.load),height(t),1);
    load(t.scenario == "demand") = "step";
    if any(t.M ~= job.M | t.K ~= job.K | t.T ~= job.T | t.load ~= load ...
            | abs(t.faultyWeight - weight) > 1e-9)
        problem = "other M, K, T, load or faulty weight than expected";
    end
end

function printFailures(out)
    bad = out.summary.status ~= "ok";
    fallbacks = out.rows.fallback;
    fprintf('  %d fallback steps, %d cases not ok\n',sum(fallbacks),sum(bad));
    for name = methodNames()
        steps = sum(fallbacks(out.rows.method == name{1}));
        cases = sum(bad & out.summary.method == name{1});
        if steps > 0 || cases > 0
            fprintf('    %s: %d fallback steps, %d cases not ok\n',name{1},steps,cases);
        end
    end
end

function runPilot(folder)
    % Load the solvers once, so one-off start-up time is not projected.
    run_batch(struct('M',1,'K',3,'T',2,'seeds',1,'methods',{methodNames()}, ...
        'scenarios',{{'clean'}},'outDir',''));

    all4 = {'clean','spike','drift','demand'};
    jobs = [ ...
        makeJob('pilot','M1K3_congestion',1,3,100,1:3,all4,'congestion',[]), ...
        makeJob('pilot','M3K3_congestion',3,3,100,1:3,all4,'congestion',[]), ...
        makeJob('pilot','M1K3_light',1,3,100,1:3,all4(1:3),'light',[]), ...
        makeJob('pilot','M3K3_light',3,3,100,1:3,all4(1:3),'light',[])];
    secondsPerStep = zeros(size(jobs));     % wall-clock, per step and method
    for i = 1:numel(jobs)
        clock = tic;
        runJob(jobs(i),folder);
        seconds = toc(clock);
        nSteps = stepCount(jobs(i))*numel(methodNames());
        secondsPerStep(i) = seconds/nSteps;
        fprintf('  %.1f s for %d method-steps (%.2f ms each)\n', ...
            seconds,nSteps,1000*secondsPerStep(i));
    end
    plot_A(folder);
    printProjection(jobs,secondsPerStep);
end

function printProjection(measured,secondsPerStep)
    jobs = fullJobs();
    nMethods = numel(methodNames());
    fprintf('\nProjected time of main(''full''), from the pilot''s wall-clock time per step:\n');
    total = 0;
    for part = unique({jobs.part},'stable')
        steps = 0;
        minutes = 0;
        for job = jobs(strcmp({jobs.part},part{1}))
            n = stepCount(job);
            same = [measured.M] == job.M & strcmp({measured.load},job.load);
            steps = steps + n;
            minutes = minutes + n*nMethods*secondsPerStep(same)*max(1,job.K/3)/60;
        end
        fprintf('  %-8s %7d steps per method  %6.1f min\n',part{1},steps,minutes);
        total = total + minutes;
    end
    fprintf('  total    %.0f min\n',total);
    fprintf(['K > 3 was not measured: its time per step is extrapolated as ' ...
        'K/3 times the K=3 value.\n']);
end
