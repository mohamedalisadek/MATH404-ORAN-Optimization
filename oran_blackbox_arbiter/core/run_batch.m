function out = run_batch(spec)
% RUN_BATCH  Matched clean, fault and demand runs over seeds and methods.
%   out = run_batch(spec) takes spec.M, K, T, seeds, methods (cellstr of
%   run_case method names), scenarios (cellstr of 'clean', 'spike', 'drift',
%   'demand') and outDir (folder to write to; '' or "" writes nothing).
%   Optional: faultyWeight (weight of xApp 2, the faulted one, inside (0,1),
%   the others splitting the rest equally; [] keeps the default weights),
%   load (traffic of clean, spike and drift: 'congestion', the default, or
%   'light'; demand always uses the 'step' trace), radio (fields merged into
%   cfg.radio) and mock (marks every result as mock, which can never be
%   exported: core:MockExport).
%
%   spike and drift are paired with the clean run of the same seed and
%   method, which is run even when 'clean' is not requested; it is then left
%   out of out.rows and out.summary. out.rows holds the step rows of all
%   requested cases, out.summary one row per seed, scenario and method (its
%   load is 'step' for demand rows; run_id, which includes it, matches the
%   rows), and out.files the files written to outDir (none when outDir is empty):
%   runs.csv, summary.csv, failures.csv, faults.csv and runs.mat.
%   radio.stepIndex is the step of the demand change (default floor(T/2)+1);
%   radio.scenario is not accepted, as scenario and load choose it. A
%   faultyWeight, spike or drift needs K >= 2.
%   Errors core:UnknownScenario, core:UnknownLoad, core:InvalidSpec,
%   core:InvalidOutDir and core:MockExport.

    deadline_ms = 100;      % the control interval
    spec = withDefaults(spec);
    if ~(ischar(spec.load) || (isstring(spec.load) && isscalar(spec.load))) ...
            || ~any(strcmp(spec.load,{'congestion','light'}))
        error('core:UnknownLoad','load must be ''congestion'' or ''light''.');
    end
    outDir = checkOutDir(spec.outDir);
    if isfield(spec.radio,'scenario')
        error('core:InvalidSpec','radio.scenario is set by scenarios and load.');
    end
    [cfg,w,u0] = default_config(spec.M,spec.K,spec.T);
    for name = fieldnames(spec.radio).'
        cfg.radio.(name{1}) = spec.radio.(name{1});
    end
    if ~isfield(cfg.radio,'stepIndex')
        cfg.radio.stepIndex = floor(cfg.T/2) + 1;
    end
    weightLabel = 'def';
    if ~isempty(spec.faultyWeight)
        value = spec.faultyWeight;
        if ~(isnumeric(value) && isreal(value) && isscalar(value) && value > 0 && value < 1)
            error('core:InvalidSpec','faultyWeight must be inside (0,1).');
        end
        w = repmat((1-spec.faultyWeight)/(cfg.K-1),cfg.K,1);
        w(2) = spec.faultyWeight;
        weightLabel = sprintf('%.10g',spec.faultyWeight);
    end

    methodList = unique(reshape(spec.methods,1,[]),'stable');
    seeds = unique(spec.seeds,'stable');
    requested = unique(reshape(spec.scenarios,1,[]),'stable');
    unknown = setdiff(requested,{'clean','spike','drift','demand'});
    if ~isempty(unknown)
        error('core:UnknownScenario','Unknown scenario ''%s''.',unknown{1});
    end
    needsTwo = ~isempty(spec.faultyWeight) || any(ismember({'spike','drift'},requested));
    if cfg.K < 2 && needsTwo
        error('core:InvalidSpec','faultyWeight, spike and drift need K >= 2.');
    end
    scenarios = requested;
    if any(ismember({'spike','drift'},requested))   % clean first, for pairing
        scenarios = [{'clean'}, setdiff(requested,{'clean'},'stable')];
    end

    % Warm up: one untimed solve per method before the first timed case.
    warm = make_trace(withScenario(cfg,'congestion'),seeds(1));
    for m = 1:numel(methodList)
        run_case(cfg,methodList{m},warm(1),w,u0,[],struct());
    end

    nCases = numel(seeds)*numel(scenarios)*numel(methodList);
    [rows,summary,faults,failures,cases] = deal(cell(nCases,1));
    traces = cell(0,1);
    i = 0;
    for seed = reshape(seeds,1,[])
        traceOf = struct();     % one trace per radio setting of this seed
        clean = cell(numel(methodList),1);
        for s = 1:numel(scenarios)
            scenario = scenarios{s};
            [setting,fault] = scenarioSetup(scenario,cfg.T,char(spec.load));
            c = withScenario(cfg,setting);
            if ~isfield(traceOf,setting)
                traceOf.(setting) = make_trace(c,seed);
                traces{end+1,1} = struct('seed',seed,'setting',setting, ...
                    'trace',traceOf.(setting)); %#ok<AGROW>
            end
            for m = 1:numel(methodList)
                i = i + 1;
                method = methodList{m};
                run_id = sprintf('M%d_K%d_T%d_w%s_%s_%s_%s_s%d', ...
                    cfg.M,cfg.K,cfg.T,weightLabel,setting,scenario,method,seed);
                opts = struct('seed',seed,'scenario',scenario,'run_id',run_id, ...
                    'mock',spec.mock);
                res = run_case(c,method,traceOf.(setting),w,u0,fault,opts);
                if res.mock     % checked long before anything is written
                    error('core:MockExport','Mock results can never be exported.');
                end

                failures{i} = table(repmat(string(run_id),numel(res.log),1), ...
                    string(res.log(:)),'VariableNames',{'run_id','message'});
                cases{i} = struct('run_id',run_id,'seed',seed,'scenario',scenario, ...
                    'method',method,'status',res.status,'X',res.X,'U',res.U);
                if strcmp(scenario,'clean')
                    clean{m} = res;
                end
                if ~ismember(scenario,requested)
                    continue
                end

                switch scenario
                    case {'spike','drift'}
                        metrics = summarize_runs(clean{m},res,deadline_ms,[]);
                    case 'demand'
                        metrics = summarize_runs(res,[],deadline_ms,cfg.radio.stepIndex);
                    otherwise
                        metrics = summarize_runs(res,[],deadline_ms,[]);
                end
                summary{i} = summaryRow(cfg,w,run_id,seed,scenario,setting,method, ...
                    res.status,metrics);
                rows{i} = res.rows;
                faults{i} = faultRecords(res,fault,run_id);
            end
        end
    end

    rows = vertcat(rows{:});
    summary = struct2table(vertcat(summary{:}),'AsArray',true);
    out = struct('rows',rows,'summary',summary,'files',{cell(0,1)});
    if isempty(outDir)
        return
    end

    if ~isfolder(outDir)
        mkdir(outDir);
    end
    faults = vertcat(emptyFaults(),faults{:});
    failures = vertcat(failures{:});
    names = {'runs.csv';'summary.csv';'failures.csv';'faults.csv';'runs.mat'};
    out.files = fullfile(outDir,names);
    writetable(rows,out.files{1});
    writetable(summary,out.files{2});
    writetable(failures,out.files{3});
    writetable(faults,out.files{4});
    saved = struct('cfg',cfg,'w',w,'u0',u0,'traces',vertcat(traces{:}), ...
        'cases',vertcat(cases{:}),'matlabVersion',version,'toolboxes',ver);
    save(out.files{5},'-struct','saved');
end

function spec = withDefaults(spec)
    defaults = struct('faultyWeight',[],'load','congestion','radio',struct(), ...
        'mock',false);
    for name = fieldnames(defaults).'
        if ~isfield(spec,name{1})
            spec.(name{1}) = defaults.(name{1});
        end
    end
end

function outDir = checkOutDir(value)
    isText = (ischar(value) && (isrow(value) || isempty(value))) ...
        || (isstring(value) && isscalar(value) && ~ismissing(value));
    if ~isText || isfile(value)
        error('core:InvalidOutDir','outDir must be a folder name or empty.');
    end
    outDir = char(value);
end

function cfg = withScenario(cfg,setting)
    cfg.radio.scenario = setting;
end

function [setting,fault] = scenarioSetup(scenario,T,load)
% D's trace setting and the fault of one scenario.
    setting = load;
    fault = struct('kind','none');
    start = max(1,floor(T/2));
    switch scenario
        case 'spike'
            fault = struct('kind','spike','xapp',2,'start',start,'rate',0);
        case 'drift'
            fault = struct('kind','drift','xapp',2,'start',start,'rate',2/T);
        case 'demand'
            setting = 'step';
    end
end

function row = summaryRow(cfg,w,run_id,seed,scenario,setting,method,status,metrics)
    weight = NaN;       % xApp 2 does not exist when K = 1
    if cfg.K > 1
        weight = w(2);
    end
    row = struct('run_id',string(run_id),'M',cfg.M,'K',cfg.K,'T',cfg.T, ...
        'faultyWeight',weight,'seed',seed,'scenario',string(scenario), ...
        'load',string(setting),'method',string(method),'status',string(status));
    for name = fieldnames(metrics).'
        row.(name{1}) = metrics.(name{1});
    end
end

function records = faultRecords(res,fault,run_id)
% One row per completed step with an active fault. res.U already holds the
% faulted proposals; inject_fault only says at which steps the fault applies.
    records = emptyFaults();
    if strcmp(fault.kind,'none')
        return
    end
    n = size(res.U,3);
    active = false(n,1);
    value = strings(n,1);
    for t = 1:n
        [~,rec] = inject_fault(res.U(:,:,t),fault,t);
        active(t) = ~isnan(rec.t);
        if active(t)
            value(t) = mat2str(res.U(:,fault.xapp,t));
        end
    end
    t = find(active);
    records = table(repmat(string(run_id),numel(t),1),t, ...
        repmat(fault.xapp,numel(t),1),value(t), ...
        'VariableNames',{'run_id','t','xapp','value'});
end

function records = emptyFaults()
    records = table(strings(0,1),zeros(0,1),zeros(0,1),strings(0,1), ...
        'VariableNames',{'run_id','t','xapp','value'});
end
