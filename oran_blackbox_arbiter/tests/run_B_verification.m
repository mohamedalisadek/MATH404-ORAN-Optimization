function run_B_verification()
% RUN_B_VERIFICATION  Regenerate every file in results/B from real solver runs.
%   From the project root:  addpath('lp','tests'); run_B_verification
%   The sweep also calls C's solve_kkt so the QP can be drawn for comparison.

    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(fullfile(root, 'lp'), fullfile(root, 'qp'), fullfile(root, 'tests'));
    out = fullfile(root, 'results', 'B');
    if ~exist(out, 'dir'), mkdir(out); end

    logFile = fullfile(out, 'test_B_log.txt');
    if exist(logFile, 'file'), delete(logFile); end
    diary(logFile);
    closeLog = onCleanup(@() diary('off'));
    test_B();
    clear closeLog

    writetable(faultSweep(),  fullfile(out, 'fault_sweep.csv'));
    writetable(tieCases(),    fullfile(out, 'tie_cases.csv'));
    writetable(timeSolver(),  fullfile(out, 'runtime_residuals.csv'));
    run(fullfile(out, 'plot_fault_sweep.m'));
    fprintf('Saved Member B results in %s\n', out);
end

function T = faultSweep()
% Two healthy xApps stay near x0. The third asks for power 1 at 0.9 instead
% of 0.4 (27.5 W instead of 15 W). Healthy weight is split equally.
    cfg = b_reference_case();
    x0 = [.4; .2; .5; .3];
    faulty = [.9; .2; .5; .3];
    weights = unique(round([.05:.05:.95, .1 .3 .49 .50 .51 .7], 2));
    rows = {};
    for spread = [0 .02]
        H = [x0 - [spread; 0; 0; 0], x0 + [spread; 0; 0; 0]];
        for a = weights
            w = [(1-a)/2; (1-a)/2; a];
            lpClean = solve_lp([H x0], w, x0, cfg);
            lpFault = solve_lp([H faulty], w, x0, cfg);
            qpClean = solve_kkt([H x0], w, x0, cfg);
            qpFault = solve_kkt([H faulty], w, x0, cfg);
            assert(all([lpClean.exitflag lpFault.exitflag qpClean.exitflag qpFault.exitflag] == 1));
            bound = NaN;                     % no guarantee from one half upward
            if a < .5
                bound = 2*sum(abs(H - x0), 1)*w(1:2) / (1 - 2*a);
            end
            rows(end+1, :) = {spread, a, norm(lpFault.action - lpClean.action, 1), ...
                norm(lpFault.action - x0, 1), bound, norm(qpFault.action - qpClean.action, 1)}; %#ok<AGROW>
        end
    end
    T = cell2table(rows, 'VariableNames', {'healthySpread', 'faultyWeight', ...
        'lpDeviation', 'lpDistanceFromReference', 'lpBound', 'qpDeviation'});
end

function T = tieCases()
    [cfg, U, w, v] = b_reference_case();
    x0 = [.4; .2; .5; .3];
    rows = {};
    for last = [.4 .6 .9]                    % faulty weight exactly one half
        s = solve_lp([x0 x0 [.9; x0(2:4)]], [.25; .25; .5], [last; x0(2:4)], cfg);
        rows(end+1, :) = record('faulty weight 0.5', [last; x0(2:4)], s); %#ok<AGROW>
    end
    U(3,:) = .65;  U(4,:) = .50;             % binding share budget
    for shares = [.55 .50; .45 .40]
        last = [v(1:2); shares];
        rows(end+1, :) = record('all request shares .65 and .50', last, solve_lp(U, w, last, cfg)); %#ok<AGROW>
    end
    T = cell2table(rows, 'VariableNames', {'case', 'previousAction', 'action', 'cost', 'movement'});
end

function row = record(name, last, s)
    row = {name, mat2str(last.', 4), mat2str(round(s.action.', 6)), s.objective, s.info.movement};
end

function T = timeSolver()
% Full solve_lp time on random inputs: validation, assembly, 3 LPs, checks.
    rs = RandStream('mt19937ar', 'Seed', 404);
    runs = 200;
    rows = {};
    for size3 = [1 3 1 3; 2 2 2 2; 3 3 15 15]
        M = size3(1);  N = size3(2);  K = size3(3);  d = 2*M*N;
        ms = zeros(runs, 1);  res = zeros(runs, 3);
        for t = 0:runs                       % t = 0 warms up and is not recorded
            U = rand(rs, d, K);
            w = .05 + rand(rs, K, 1);  w = w/sum(w);
            con = struct('lb', repelem([0; .2], M*N, 1), 'ub', ones(d, 1), ...
                'Aineq', kron(eye(2*M), ones(1, N)), 'bineq', repelem([1.2; 1], M, 1));
            s = solve_lp(U, w, repelem([.5; .4], M*N, 1), struct('con', con));
            assert(s.exitflag == 1);
            if t > 0
                ms(t) = s.runtime_ms;
                res(t, :) = [s.info.residuals.primal, s.info.residuals.dualityGap, s.info.costGiveback];
            end
        end
        ms = sort(ms);
        q = @(p) ms(ceil(p*runs));
        rows(end+1, :) = [{M, N, K, d*(K + 2), 2*M + 2*d*(K + 1), runs, q(.5), q(.95), q(.99), ms(end), ...
            mean(ms > 100)}, num2cell(max(res, [], 1)), {version}]; %#ok<AGROW>
    end
    T = cell2table(rows, 'VariableNames', {'cells', 'slices', 'xApps', 'unknowns', 'rows', 'runs', ...
        'median_ms', 'p95_ms', 'p99_ms', 'max_ms', 'fractionOver100ms', ...
        'worstViolation', 'worstDualityGap', 'worstCostGiveback', 'matlabVersion'});
end
