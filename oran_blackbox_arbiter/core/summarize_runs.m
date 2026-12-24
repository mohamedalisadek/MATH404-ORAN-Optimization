function s = summarize_runs(clean,fault,deadline_ms,stepIndex)
% SUMMARIZE_RUNS  Metrics of one case, optionally against its clean run.
%   s = summarize_runs(clean,fault,deadline_ms,stepIndex) takes res structs
%   from run_case (fault may be []). meanDeviation and peakDeviation compare
%   the fault run with the clean run; they are NaN without a fault run or
%   when the two completed different numbers of steps. All other metrics
%   describe the fault run if given, otherwise the clean run. responseSteps
%   counts the steps from stepIndex (the demand change, [] if none) until the
%   action stays within .05 of its mean over the last 20% of the run; NaN if
%   it never does. missedFraction counts a step without a runtime (its solver
%   threw or its result lacked fields) as missed; the runtime percentiles
%   ignore it. maxViolation is the largest over the steps, meanJabs and
%   meanJsq are means over the steps, and incompleteCount counts the accepted
%   solves that stopped early (exitflag 0). Metrics over no steps are NaN.

    res = clean;
    if ~isempty(fault)
        res = fault;
    end
    X = res.X;
    [d,n] = size(X);

    meanDeviation = NaN;
    peakDeviation = NaN;
    if ~isempty(fault) && n > 0 && isequal(size(X),size(clean.X))
        gap = abs(X - clean.X);
        meanDeviation = sum(gap,'all')/(n*d);
        peakDeviation = max(sum(gap,1))/d;
    end
    TV = NaN;
    if n > 1
        TV = sum(abs(diff(X,1,2)),'all')/((n-1)*d);
    end

    runtime = res.rows.runtime_ms;
    fallbackCount = NaN;
    nanCount = NaN;
    missedFraction = NaN;
    maxViolation = NaN;
    incompleteCount = NaN;
    if n > 0
        fallbackCount = sum(res.rows.fallback);
        nanCount = sum(isnan(res.kpi{:,:}),'all');
        missedFraction = mean(runtime > deadline_ms | isnan(runtime));
        maxViolation = max(res.rows.maxViolation);
        incompleteCount = sum(res.tieIncomplete);
    end
    energy = res.rows.energy_J;
    bits = res.kpi.bitsPerJ.*energy;    % per-step bits, so the ratio is of totals

    s = struct('meanDeviation',meanDeviation,'peakDeviation',peakDeviation,'TV',TV, ...
        'medianMs',median(runtime,'omitnan'),'p95Ms',prctile(runtime,95), ...
        'p99Ms',prctile(runtime,99),'missedFraction',missedFraction, ...
        'loopMedianMs',median(res.loop_ms,'omitnan'), ...
        'fallbackCount',fallbackCount,'nanCount',nanCount, ...
        'bitsPerJ',sum(bits,'omitnan')/sum(energy), ...
        'responseSteps',responseSteps(X,stepIndex), ...
        'servedMean_bps',mean(res.rows.served_bps_total,'omitnan'), ...
        'demandSatisfaction',mean(res.kpi.demandSatisfaction,'omitnan'), ...
        'jain',mean(res.kpi.jain,'omitnan'), ...
        'maxViolation',maxViolation,'meanJabs',mean(res.rows.Jabs), ...
        'meanJsq',mean(res.rows.Jsq),'incompleteCount',incompleteCount);
end

function steps = responseSteps(X,stepIndex)
    steps = NaN;
    n = size(X,2);
    if isempty(stepIndex) || n < stepIndex
        return
    end
    settled = mean(X(:,n-ceil(n/5)+1:n),2);
    outside = max(abs(X - settled),[],1) > .05;
    lastOutside = find(outside,1,'last');
    if isempty(lastOutside)
        lastOutside = 0;
    end
    first = max(stepIndex,lastOutside+1);   % first step from which it stays
    if first <= n
        steps = first - stepIndex;
    end
end
