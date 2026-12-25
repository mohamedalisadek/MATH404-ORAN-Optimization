function run_comparison(part)
% RUN_COMPARISON  Supplementary comparison study. Writes results/extra/.
%   run_comparison                everything, in order
%   run_comparison('M1_heavy')    one fault grid: M1_heavy, M1_light,
%                                 M3_heavy or M3_light (these may run in
%                                 parallel MATLAB sessions)
%   run_comparison('solver')      LP by linprog against LP by prices, and
%                                 timing. Run it with nothing else running.
%   run_comparison('summary')     summary tables from the saved grids
%   run_comparison('plot')        figures from the saved tables
%   From the project root: addpath('experiments'); run_comparison
%   It uses the traces, limits and xApps of core/ and radio/ and changes no
%   file or result of the main study.

    root = fileparts(fileparts(mfilename('fullpath')));
    for name = {'core', 'lp', 'qp', 'radio', 'experiments'}
        addpath(fullfile(root, name{1}));
    end
    out = fullfile(root, 'results', 'extra');
    if ~exist(out, 'dir'), mkdir(out); end
    grids = {'M1_heavy', 'M1_light', 'M3_heavy', 'M3_light'};
    if nargin < 1
        cellfun(@(g) faultGrid(g, out), grids);
        solverStudy(out);
        summarize(grids, out);
        plot_comparison(out);
        return;
    end
    switch part
        case grids,     faultGrid(part, out);
        case 'solver',  solverStudy(out);
        case 'summary', summarize(grids, out);
        case 'plot',    plot_comparison(out);
        otherwise, error('comparison:UnknownPart', 'Unknown part ''%s''.', part);
    end
end

function [names, solvers] = methodList()
    list = { ...
        'lp',             @solve_lp_price
        'lp_fill',        @lp_fill
        'qp',             @solve_kkt
        'average',        @(U, w, v, c) run_baseline('average', U, w, v, c)
        'priority',       @(U, w, v, c) run_baseline('priority', U, w, v, c)
        'energy_first',   @(U, w, v, c) simple_rule('energy_first', U, w, v, c)
        'hold_default',   @(U, w, v, c) simple_rule('hold_default', U, w, v, c)
        'exclude_energy', @(U, w, v, c) simple_rule('exclude_energy', U, w, v, c)};
    names = list(:, 1);
    solvers = list(:, 2);
end

function faultGrid(part, out)
% Clean run plus six one-step faults (3 xApps, asking for 1 or 0) per method.
    T = 100;
    seeds = 1:30;
    M = sscanf(part, 'M%d');
    traffic = extractAfter(part, '_');
    [cfg, w, u0] = default_config(M, 3, T);
    cfg.radio.scenario = 'congestion';
    if strcmp(traffic, 'light'), cfg.radio.scenario = 'light'; end
    [names, solvers] = methodList();
    rows = cell(0, 16);
    for seed = seeds
        trace = make_trace(cfg, seed);
        for m = 1:numel(names)
            clean = compare_case(cfg, solvers{m}, trace, w, u0, []);
            rows(end+1, :) = record(M, traffic, seed, names{m}, 0, 'none', clean, clean); %#ok<AGROW>
            for xapp = 1:3
                for value = [1 0]
                    fault = struct('xapp', xapp, 'start', T/2, 'value', value);
                    run = compare_case(cfg, solvers{m}, trace, w, u0, fault);
                    asks = 'everything';
                    if value == 0, asks = 'nothing'; end
                    rows(end+1, :) = record(M, traffic, seed, names{m}, xapp, asks, run, clean); %#ok<AGROW>
                end
            end
        end
    end
    grid = cell2table(rows, 'VariableNames', {'M', 'load', 'seed', 'method', 'faultyXapp', 'asks', ...
        'peakShift', 'meanShift', 'outsideHealthyRange', 'budgetActive', 'served_bps', ...
        'bitsPerJ', 'demandSatisfaction', 'jain', 'allocated', 'movement'});
    writetable(grid, fullfile(out, ['faults_' part '.csv']));
    fprintf('%s: %d runs, no solver failure.\n', part, height(grid));

    function row = record(M, traffic, seed, name, xapp, asks, run, clean)
        gap = sum(abs(run.X - clean.X), 1)/size(run.X, 1);
        settled = 11:numel(run.served);            % skip the start-up steps
        row = {M, traffic, seed, name, xapp, asks, max(gap), mean(gap), run.outside, ...
            run.budgetActive, mean(run.served(settled)), ...
            sum(run.served(settled))*cfg.dt_s/sum(run.energy(settled)), ...
            sum(run.served(settled))/sum(run.demand(settled)), mean(run.jain(settled)), ...
            mean(run.allocated(settled)), mean(run.movement(settled))};
    end
end

function solverStudy(out)
% Same random problems for both LP solvers, C's KKT solver and quadprog.
    runs = 500;
    rs = RandStream('mt19937ar', 'Seed', 404);
    rows = {};
    for size2 = [1 3 1 3; 3 3 15 15]
        M = size2(1);  K = size2(2);
        [cfg, w, v] = default_config(M, K, 1);
        cfg.con = build_constraints(v, cfg);
        ms = zeros(runs, 4);
        gap = zeros(runs, 3);
        for t = 0:runs                             % t = 0 warms up
            U = rand(rs, 4*M, K);
            a = solve_lp(U, w, v, cfg);
            b = solve_lp_price(U, w, v, cfg);
            k = solve_kkt(U, w, v, cfg);
            q = solve_qp(U, w, v, cfg);
            assert(all([a.exitflag b.exitflag k.exitflag q.exitflag] == 1));
            if t > 0
                ms(t, :) = [a.runtime_ms b.runtime_ms k.runtime_ms q.runtime_ms];
                gap(t, :) = [norm(a.action - b.action, inf), abs(a.objective - b.objective), ...
                    b.info.residuals.dualityGap];
            end
        end
        s = sort(ms);
        names = {'lp_linprog', 'lp_price', 'qp_kkt', 'qp_quadprog'};
        for m = 1:4
            rows(end+1, :) = {M, K, names{m}, runs, s(runs/2, m), s(.95*runs, m), s(.99*runs, m), ...
                s(end, m), mean(ms(:, m) > 100), max(gap(:, 1)), max(gap(:, 2)), max(gap(:, 3)), ...
                version}; %#ok<AGROW>
        end
        fprintf('M=%d K=%d median ms: %s\n', M, K, mat2str(round(s(runs/2, :), 3)));
    end
    writetable(cell2table(rows, 'VariableNames', {'M', 'K', 'solver', 'runs', 'median_ms', ...
        'p95_ms', 'p99_ms', 'max_ms', 'fractionOver100ms', 'lpWorstActionGap', 'lpWorstCostGap', ...
        'lpWorstDualityGap', 'matlabVersion'}), fullfile(out, 'solver_comparison.csv'));
end

function summarize(grids, out)
% Means over seeds, plus paired seed counts of LP against QP.
    all = [];
    for g = grids
        all = [all; readtable(fullfile(out, ['faults_' g{1} '.csv']), 'TextType', 'string')]; %#ok<AGROW>
    end
    keys = {'M', 'load', 'method', 'faultyXapp', 'asks'};
    values = {'peakShift', 'meanShift', 'outsideHealthyRange', 'budgetActive', 'served_bps', ...
        'bitsPerJ', 'demandSatisfaction', 'jain', 'allocated', 'movement'};
    writetable(groupsummary(all, keys, {'mean', 'min', 'max'}, values), fullfile(out, 'summary.csv'));

    rows = {};
    for M = [1 3]
        for traffic = ["heavy" "light"]
            here = all(all.M == M & all.load == traffic, :);
            pick = @(name, xapp, asks) sortrows(here(here.method == name & ...
                here.faultyXapp == xapp & here.asks == asks, :), 'seed');
            worst = zeros(30, 2);
            for xapp = 1:3
                for asks = ["everything" "nothing"]
                    a = pick("lp", xapp, asks).peakShift;
                    b = pick("qp", xapp, asks).peakShift;
                    worst = max(worst, [a b]);
                    rows(end+1, :) = {M, traffic, "peakShift", xapp, asks, mean(a), mean(b), ...
                        sum(a < b), sum(a > b)}; %#ok<AGROW>
                end
            end
            rows(end+1, :) = {M, traffic, "worstPeakShift", 0, "any", mean(worst(:, 1)), ...
                mean(worst(:, 2)), sum(worst(:, 1) < worst(:, 2)), sum(worst(:, 1) > worst(:, 2))}; %#ok<AGROW>
            for name = ["served_bps" "allocated"]
                a = pick("lp", 0, "none").(name);
                b = pick("qp", 0, "none").(name);
                rows(end+1, :) = {M, traffic, name, 0, "none", mean(a), mean(b), sum(a < b), sum(a > b)}; %#ok<AGROW>
            end
        end
    end
    writetable(cell2table(rows, 'VariableNames', {'M', 'load', 'metric', 'faultyXapp', 'asks', ...
        'lpMean', 'qpMean', 'seedsLpLower', 'seedsLpHigher'}), fullfile(out, 'lp_vs_qp_paired.csv'));
    disp('Wrote summary.csv and lp_vs_qp_paired.csv');
end
