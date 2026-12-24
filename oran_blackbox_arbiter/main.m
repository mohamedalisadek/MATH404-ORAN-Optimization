function main(mode,part)
% MAIN  Run Member A's experiments with one command.
%   main() or main('single') applies all five methods to the reference case,
%   prints the comparison table and writes results/A/single/summary.csv.
%   main('pilot') runs a short batch (M 1 and 3, K=3, T=100, 3 seeds, all
%   scenarios), draws its figures and prints the projected time of 'full'.
%   main('full') runs base1, base3, weights and scaling in that order, then
%   draws the figures of results/A/full. main('full',part) runs one of those
%   four alone and does not plot, so untimed parts can run as separate MATLAB
%   processes. The timings of 'scaling' are the ones to publish: run it with
%   nothing else running.
%   Errors main:UnknownMode and main:UnknownPart.

    if nargin < 1
        mode = 'single';
    end
    if ~any(strcmp(mode,{'single','pilot','full'}))
        error('main:UnknownMode','Mode must be ''single'', ''pilot'' or ''full''.');
    end
    parts = {'base1','base3','weights','scaling'};
    if nargin > 1
        if ~strcmp(mode,'full') || ~any(strcmp(part,parts))
            error('main:UnknownPart', ...
                'A part is one of %s, and only for mode ''full''.',strjoin(parts,', '));
        end
        parts = {char(part)};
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
            jobs = fullJobs();
            for p = 1:numel(parts)
                for job = jobs(strcmp({jobs.part},parts{p}))
                    runJob(job,fullfile(results,'full'));
                end
            end
            if nargin < 2
                plot_A(fullfile(results,'full'));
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
        sol = solve(U_prop,w,u_prev,cfg);
        x = sol.action;
        [ok,maxViolation] = check_action(x,cfg.con,cfg.tol);
        row = struct('method',string(name),'p_slice1',x(1),'p_slice2',x(2), ...
            's_slice1',x(3),'s_slice2',x(4),'cost',sol.objective, ...
            'Jabs',sum(abs(x-U_prop),1)*w,'Jsq',sum((x-U_prop).^2,1)*w, ...
            'runtime_ms',sol.runtime_ms,'maxViolation',maxViolation, ...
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

function job = makeJob(part,folder,M,K,T,seeds,scenarios,weight)
% One run_batch call: one problem size and one faulty weight ([] = default).
    job = struct('part',part,'folder',folder,'M',M,'K',K,'T',T,'seeds',seeds, ...
        'scenarios',{scenarios},'weight',weight);
end

function jobs = fullJobs()
    all4 = {'clean','spike','drift','demand'};
    jobs = [ ...
        makeJob('base1',fullfile('base','M1K3'),1,3,1000,1:30,all4,[]), ...
        makeJob('base3',fullfile('base','M3K3'),3,3,1000,1:30,all4,[])];
    for weight = [.1 .3 .49 .5 .51 .7]
        jobs(end+1) = makeJob('weights',fullfile('weights',sprintf('w%g',weight)), ...
            1,3,100,1:10,{'spike'},weight); %#ok<AGROW>
    end
    for M = [1 3]
        for K = [3 5 10 15]
            jobs(end+1) = makeJob('scaling', ...
                fullfile('scaling',sprintf('M%dK%d',M,K)), ...
                M,K,100,1:5,{'clean'},[]); %#ok<AGROW>
        end
    end
end

function n = stepCount(job)
% Controller steps of one job, per method. run_batch adds the clean run that
% spike and drift are compared with.
    scenarios = job.scenarios;
    if any(ismember({'spike','drift'},scenarios))
        scenarios = union(scenarios,{'clean'});
    end
    n = job.T*numel(job.seeds)*numel(scenarios);
end

function out = runJob(job,folder)
    fprintf('Running %s (M=%d, K=%d, T=%d, %d seeds) ...\n', ...
        job.folder,job.M,job.K,job.T,numel(job.seeds));
    spec = struct('M',job.M,'K',job.K,'T',job.T,'seeds',job.seeds, ...
        'methods',{methodNames()},'scenarios',{job.scenarios}, ...
        'faultyWeight',job.weight,'outDir',fullfile(folder,job.folder));
    out = run_batch(spec);
end

function runPilot(folder)
    all4 = {'clean','spike','drift','demand'};
    % Load the solvers once, so one-off start-up time is not projected.
    run_batch(struct('M',1,'K',3,'T',2,'seeds',1,'methods',{methodNames()}, ...
        'scenarios',{all4},'outDir',''));

    Ms = [1 3];
    secondsPerStep = zeros(size(Ms));   % wall-clock, per step and method
    for i = 1:numel(Ms)
        job = makeJob('pilot',sprintf('M%dK3',Ms(i)),Ms(i),3,100,1:3,all4,[]);
        clock = tic;
        out = runJob(job,folder);
        seconds = toc(clock);
        nSteps = stepCount(job)*numel(methodNames());
        secondsPerStep(i) = seconds/nSteps;
        fprintf(['  %.1f s for %d method-steps (%.2f ms each); ' ...
            '%d fallback steps, %d cases not ok\n'],seconds,nSteps, ...
            1000*secondsPerStep(i),sum(out.rows.fallback), ...
            sum(out.summary.status ~= "ok"));
    end
    plot_A(folder);
    printProjection(Ms,secondsPerStep);
end

function printProjection(Ms,secondsPerStep)
    jobs = fullJobs();
    nMethods = numel(methodNames());
    fprintf('\nProjected time of main(''full''), from the pilot''s wall-clock time per step:\n');
    total = 0;
    for part = unique({jobs.part},'stable')
        steps = 0;
        minutes = 0;
        for job = jobs(strcmp({jobs.part},part{1}))
            n = stepCount(job);
            steps = steps + n;
            minutes = minutes + ...
                n*nMethods*secondsPerStep(Ms == job.M)*max(1,job.K/3)/60;
        end
        fprintf('  %-8s %7d steps per method  %6.1f min\n',part{1},steps,minutes);
        total = total + minutes;
    end
    fprintf('  total    %.0f min\n',total);
    fprintf(['K > 3 was not measured: its time per step is extrapolated as ' ...
        'K/3 times the K=3 value.\n']);
end
