function res = run_case(cfg,method,trace,w,u0,fault,opts)
% RUN_CASE  One method on one trace, step by step from u0.
%   res = run_case(cfg,method,trace,w,u0,fault,opts) takes method as
%   'priority', 'average', 'lp', 'qp', 'kkt' or a handle
%   sol = method(U_prop,w,u_prev,cfg), trace from make_trace, and fault as
%   for inject_fault ([] or kind 'none' for a clean run). All opts fields are
%   optional: seed, scenario, run_id (labels copied into the rows), mock and
%   replayPrev (d x T; step t then starts from replayPrev(:,t) instead of the
%   last executed action).
%
%   res.rows holds one row per completed step, res.X (d x T) the executed
%   actions, res.U (d x K x T) the proposals given to the solver, res.kpi the
%   radio ratios (NaN when undefined), res.loop_ms the step times,
%   res.tieIncomplete the accepted exitflag-0 steps and res.log the messages.
%   A solver that throws, reports failure, returns an infeasible action
%   or lacks action, exitflag, feasible or runtime_ms is replaced by the
%   previous action (rows.fallback). res.status is 'ok', 'stopped' (the
%   previous action is infeasible) or 'unavailable' (linprog or quadprog is
%   missing or unlicensed, no rows). Errors core:UnknownMethod,
%   core:InvalidOptions (unknown opts field or wrong replayPrev size) and
%   core:InfeasibleConfig from build_constraints.

    opts = withDefaults(opts);
    if isempty(fault)
        fault = struct('kind','none');
    end
    [solver,methodName,needs] = pickSolver(method);

    T = numel(trace);
    d = numel(u0);
    if ~isempty(opts.replayPrev) && ~isequal(size(opts.replayPrev),[d T])
        error('core:InvalidOptions','replayPrev must be %d x %d.',d,T);
    end
    X = zeros(d,T);
    U = zeros(d,cfg.K,T);
    messages = cell(0,1);
    tieIncomplete = false(T,1);
    fallback = false(T,1);
    [loop_ms,faultyWeight,exitflag,runtime_ms,maxViolation,Jabs,Jsq, ...
        movement,served,energy,allocated,satisfaction,bitsPerJ,jain] = deal(nan(T,1));

    status = 'ok';
    n = 0;      % completed steps
    if ~isempty(needs) && (exist(needs,'file') == 0 ...
            || ~license('test','Optimization_Toolbox'))
        status = 'unavailable';
        messages{end+1,1} = sprintf( ...
            '%s not found or not licensed: Optimization Toolbox is required.',needs);
        T = 0;
    end

    u_last = u0;
    for t = 1:T
        stepTimer = tic;
        obs = trace(t);
        u_prev = u_last;
        if ~isempty(opts.replayPrev)
            u_prev = opts.replayPrev(:,t);
        end
        try
            cfg.con = build_constraints(u_prev,cfg);
        catch err
            if ~strcmp(err.identifier,'core:InfeasibleAction')
                rethrow(err)
            end
            status = 'stopped';
            messages{end+1,1} = sprintf('step %d: stopped, %s: %s', ...
                t,err.identifier,err.message); %#ok<AGROW>
            break
        end

        U_prop = propose_actions(obs,u_prev,cfg);
        U_prop = inject_fault(U_prop,fault,t);

        [x,exitflag(t),runtime_ms(t),reason,detail] = trySolver(solver,U_prop,w,u_prev,cfg);
        if isempty(reason)
            tieIncomplete(t) = exitflag(t) == 0;
            if tieIncomplete(t)
                messages{end+1,1} = sprintf( ...
                    'step %d: solver stopped early (exitflag 0)%s',t,detail); %#ok<AGROW>
            end
        else
            fallback(t) = true;
            x = u_prev;
            messages{end+1,1} = sprintf('step %d: fallback, %s',t,reason); %#ok<AGROW>
        end
        [ok,maxViolation(t)] = check_action(x,cfg.con,cfg.tol);
        if ~ok
            status = 'stopped';
            messages{end+1,1} = sprintf('step %d: stopped, previous action infeasible',t); %#ok<AGROW>
            break
        end

        kpi = evaluate_radio(to_physical(x,cfg),obs,cfg);

        X(:,t) = x;
        U(:,:,t) = U_prop;
        if ~strcmp(fault.kind,'none')
            faultyWeight(t) = w(fault.xapp);
        end
        Jabs(t) = sum(abs(x - U_prop),1)*w;
        Jsq(t) = sum((x - U_prop).^2,1)*w;
        movement(t) = sum(abs(x - u_prev));
        served(t) = sum(kpi.served_bps);
        energy(t) = kpi.energy_J;
        allocated(t) = mean(kpi.allocatedShare);
        satisfaction(t) = kpi.demandSatisfaction;
        bitsPerJ(t) = kpi.bitsPerJ;
        jain(t) = kpi.jain;
        u_last = x;
        n = t;
        loop_ms(t) = toc(stepTimer)*1000;
    end

    k = (1:n).';
    label = @(value) repmat(string(value),n,1);
    rows = table(label(opts.run_id),repmat(opts.seed,n,1),label(opts.scenario), ...
        label(methodName),k,faultyWeight(k),exitflag(k),fallback(k), ...
        runtime_ms(k),maxViolation(k),Jabs(k),Jsq(k),movement(k),served(k), ...
        energy(k),allocated(k),'VariableNames',{'run_id','seed','scenario', ...
        'method','t','faultyWeight','exitflag','fallback','runtime_ms', ...
        'maxViolation','Jabs','Jsq','movement','served_bps_total','energy_J', ...
        'allocatedMean'});
    kpiTable = table(satisfaction(k),bitsPerJ(k),jain(k), ...
        'VariableNames',{'demandSatisfaction','bitsPerJ','jain'});

    res = struct('rows',rows,'X',X(:,k),'U',U(:,:,k),'kpi',kpiTable, ...
        'log',{messages},'mock',opts.mock,'status',status,'loop_ms',loop_ms(k), ...
        'tieIncomplete',tieIncomplete(k));
end

function opts = withDefaults(given)
    opts = struct('seed',NaN,'scenario','','run_id','','mock',false,'replayPrev',[]);
    unknown = setdiff(fieldnames(given),fieldnames(opts));
    if ~isempty(unknown)
        error('core:InvalidOptions','Unknown option ''%s''.',unknown{1});
    end
    for name = fieldnames(given).'
        opts.(name{1}) = given.(name{1});
    end
end

function [solver,name,needs] = pickSolver(method)
% needs names the toolbox function the method cannot run without.
    needs = '';
    if isa(method,'function_handle')
        solver = method;
        name = func2str(method);
        return
    end
    name = method;
    switch method
        case {'priority','average'}
            solver = @(U,w,v,cfg) run_baseline(method,U,w,v,cfg);
        case 'lp'
            solver = @solve_lp;
            needs = 'linprog';
        case 'qp'
            solver = @solve_qp;
            needs = 'quadprog';
        case 'kkt'
            solver = @solve_kkt;
        otherwise
            error('core:UnknownMethod','Unknown method ''%s''.',method);
    end
end

function [x,exitflag,runtime_ms,reason,detail] = trySolver(solver,U_prop,w,u_prev,cfg)
% Run one solver and check its answer. reason is empty when x may be executed;
% detail is ': ' and the solver's own message, when it has one.
    x = [];
    exitflag = -99;
    runtime_ms = NaN;
    reason = '';
    detail = '';
    try
        sol = solver(U_prop,w,u_prev,cfg);
    catch err
        reason = sprintf('solver threw %s: %s',err.identifier,err.message);
        return
    end
    needed = {'action','exitflag','feasible','runtime_ms'};
    missing = needed(~isfield(sol,needed));
    if ~isempty(missing)
        reason = ['solver result is missing ' strjoin(missing,', ')];
        return
    end
    if isfield(sol,'info') && isfield(sol.info,'message')
        detail = sprintf(': %s',sol.info.message);
    end
    x = sol.action;
    exitflag = sol.exitflag;
    runtime_ms = sol.runtime_ms;

    [ok,violation] = check_action(x,cfg.con,cfg.tol);
    if ~sol.feasible || exitflag < 0
        reason = sprintf('solver reported failure (exitflag %g)%s',exitflag,detail);
    elseif ~ok
        reason = sprintf('action failed the check (maxViolation %.3e)',violation);
    end
end
