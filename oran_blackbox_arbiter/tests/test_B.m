function stats = test_B(solver)
% TEST_B  Acceptance tests for Member B (LP and robustness).
%   From the project root:  addpath('lp','tests'); test_B
%   test_B(@solve_lp_price) runs the same tests on the price-based solver.
%   solve_lp needs the Optimization Toolbox. Does not use A, C or D.

    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(fullfile(root, 'lp'), fullfile(root, 'tests'));
    if nargin < 1, solver = @solve_lp; end
    TOL = 1e-6;      % shared action and cost tolerance of the team
    [cfg, U, w, v] = b_reference_case();
    fprintf('=== Member B LP tests, %s (MATLAB %s) ===\n', func2str(solver), version);

    %% 1. Shared fixture and the sol contract
    sol = solver(U, w, v, cfg);
    near(sol.action, [.4; .2; .5; .3], TOL);
    near(sol.objective, .72, TOL);
    near(sum(abs(sol.action - U), 1), [1 .2 1], TOL);
    assert(isequal(fieldnames(sol), {'action'; 'objective'; 'runtime_ms'; ...
        'feasible'; 'exitflag'; 'admission'; 'info'}));
    assert(islogical(sol.feasible) && sol.feasible && sol.exitflag == 1 && isempty(sol.admission));
    assert(isequal(size(sol.action), [4 1]) && sol.runtime_ms > 0);
    if isequal(solver, @solve_lp), assert(sol.info.rawExitflag == 1); end
    fprintf('[PASS] 1. Fixture: action [.4 .2 .5 .3], cost .72, sol contract.\n');

    %% 2. Binding share budget: everyone asks for (.65,.50)
    Ub = U;  Ub(3,:) = .65;  Ub(4,:) = .50;
    s = solver(Ub, w, v, cfg);
    assert(sum(s.action(3:4)) <= 1 + 1e-8);
    near(sum(abs(s.action(3:4) - [.65; .50])), .15, TOL);
    near(s.action(3:4), [.55; .45], TOL);           % closest optimum to u_prev
    fprintf('[PASS] 2. Binding budget: share loss .15.\n');

    %% 3. Ties on cost, then ties on movement as well
    [c1, U1, v1] = scalarCase([.2 .8], .55);
    s = solver(U1, [.5; .5], v1, c1);
    near(s.action(1), .55, TOL);  near(s.objective, .30, TOL);
    vt = v;  vt(3:4) = [.50; .40];                  % (.60,.40), (.55,.45), (.50,.50) all tie
    s = solver(Ub, w, vt, cfg);
    near(s.action, [.4; .2; .5; .5], TOL);
    p = [3 1 2];                                    % xApp order must not matter
    near(getfield(solver(Ub(:,p), w(p), vt, cfg), 'action'), s.action, TOL); %#ok<GFLD>
    fprintf('[PASS] 3. Tie rule: previous action first, then coordinate order.\n');

    %% 4. Tie-heavy grid problems against exhaustive search (no linprog)
    rs = RandStream('mt19937ar', 'Seed', 404);
    nGrid = 100;  nTied = 0;  gridErr = 0;
    for t = 1:nGrid
        [cg, Ug, wg, vg] = gridCase(rs, 1 + 2*mod(t, 2), 1 + mod(t, 3));
        [best, tied] = exhaustive(cg, Ug, wg, vg);
        s = solver(Ug/10, wg/10, vg/10, toUnit(cg));
        assert(s.exitflag == 1);
        gridErr = max(gridErr, norm(s.action - best/10, inf));
        nTied = nTied + tied;
    end
    assert(gridErr < TOL && nTied > nGrid/4);
    fprintf('[PASS] 4. %d/%d grid problems match exhaustive search (%d had cost ties, worst error %.1e).\n', ...
        nGrid, nGrid, nTied, gridErr);

    %% 5. Random problems against the dual bound (no linprog)
    nRand = 80;  gap = 0;  primal = 0;  giveback = 0;
    for t = 1:nRand
        [cr, Ur, wr, vr] = randomCase(rs);
        s = solver(Ur, wr, vr, cr);
        assert(s.exitflag == 1);
        gap = max(gap, abs(s.info.bestCost - dualOptimum(Ur, wr, cr.con)));
        primal = max(primal, s.info.residuals.primal);
        giveback = max(giveback, s.info.costGiveback);
    end
    assert(gap < 1e-8 && primal < 1e-8 && giveback < 1e-7);
    fprintf('[PASS] 5. %d/%d random 1- and 3-cell problems optimal (gap %.1e, violation %.1e, cost giveback %.1e).\n', ...
        nRand, nRand, gap, primal, giveback);

    %% 6. Robustness bound, below, at and above one half
    x0 = [.4; .2; .5; .3];  bad = [.9; .2; .5; .3];  e1 = [1; 0; 0; 0];
    for a = [.1 .3 .49 .50 .51 .7]
        wa = [(1-a)/2; (1-a)/2; a];
        s = solver([x0 x0 bad], wa, x0, cfg);
        near(s.action, x0 + (a > .5)*(bad - x0), TOL);
        if a < .5                                   % healthy proposals differ by +-0.02
            H = [x0 - .02*e1, x0 + .02*e1];
            s = solver([H bad], wa, x0, cfg);
            bound = 2*sum(abs(H - x0), 1)*wa(1:2) / (1 - 2*a);
            assert(sum(abs(s.action - x0)) <= bound + TOL);
        end
    end
    s = solver([x0 x0 bad], [.25; .25; .5], bad, cfg);
    near(s.action, bad, TOL);                       % at exactly 0.5 the last action decides
    fprintf('[PASS] 6. No shift below 0.5, tie at 0.5, capture above 0.5.\n');

    %% 7. Three cells: a limit on cell 2 must touch cell 2 only
    c3 = cfg;  c3.M = 3;
    c3.con = struct('lb', repelem([0; .2], 6, 1), 'ub', ones(12, 1), ...
        'Aineq', kron(eye(6), [1 1]), 'bineq', [1.2; 1.2; 1.2; 1; 1; 1]);
    U3 = [repmat(U(1:2,:), 3, 1); repmat(U(3:4,:), 3, 1)];
    v3 = [repmat(v(1:2), 3, 1); repmat(v(3:4), 3, 1)];
    x3 = [repmat([.4; .2], 3, 1); repmat([.5; .3], 3, 1)];
    near(getfield(solver(U3, w, v3, c3), 'action'), x3, TOL); %#ok<GFLD>
    c3.con.ub(3) = .25;  c3.con.ub(9) = .35;        % cell 2, slice 1: indices 3 and 9
    x3([3 9]) = [.25; .35];
    near(getfield(solver(U3, w, v3, c3), 'action'), x3, TOL); %#ok<GFLD>
    fprintf('[PASS] 7. Three cells keep their own limits.\n');

    %% 8. Closed loop with moving slew limits never becomes infeasible
    L = [0; 0; .15; .20];  step = [.48; .48; .35; .35];  x = v;  loop = 0;
    for t = 1:60
        cl = cfg;
        if t > 40, step = zeros(4, 1); end          % frozen limits: only x itself fits
        cl.con.lb = max(L, x - step);  cl.con.ub = min(1, x + step);
        s = solver(rand(rs, 4, 3), w, x, cl);
        assert(s.exitflag == 1);
        loop = max(loop, s.info.residuals.primal);
        x = s.action;
    end
    assert(loop < 1e-8);
    fprintf('[PASS] 8. 60 closed-loop steps stayed feasible (worst violation %.1e).\n', loop);

    %% 9. Malformed input throws, infeasible limits return a failed sol
    bad = { ...
        'lp:InvalidProposals',     [U(1:3,:); nan(1,3)], w, v, cfg
        'lp:InvalidProposals',     [], w, v, cfg
        'lp:ProposalsOutOfRange',  U + .5, w, v, cfg
        'lp:InvalidWeights',       U, w.', v, cfg
        'lp:NonPositiveWeights',   U, [.6; .4; 0], v, cfg
        'lp:WeightsDoNotSumToOne', U, [.4; .3; .2], v, cfg
        'lp:InvalidPrevAction',    U, w, v(1:3), cfg
        'lp:PrevActionOutOfRange', U, w, v + .5, cfg
        'lp:InvalidConfig',        U, w, v, []
        'lp:InvalidTolerance',     U, w, v, setfield(cfg, 'tol', -1) %#ok<*SFLD>
        'lp:MissingConstraints',   U, w, v, rmfield(cfg, 'con')
        'lp:MissingConstraints',   U, w, v, setfield(cfg, 'con', rmfield(cfg.con, 'ub'))
        'lp:InvalidBounds',        U, w, v, setfield(cfg, 'con', 'lb', [NaN; 0; .2; .2])
        'lp:BoundsOutOfRange',     U, w, v, setfield(cfg, 'con', 'ub', [2; 1; 1; 1])
        'lp:InvalidAineq',         U, w, v, setfield(cfg, 'con', 'Aineq', [0 0 1 1; 1 1 0 0])
        'lp:InvalidBineq',         U, w, v, setfield(cfg, 'con', 'bineq', [1.2 1])
        'lp:DimensionMismatch',    U, w, v, setfield(cfg, 'K', 4)};
    for t = 1:size(bad, 1)
        throws(bad{t, 1}, @() solver(bad{t, 2:5}));
    end
    cb = cfg;  cb.con.bineq(2) = .3;
    cc = cfg;  cc.con.lb(1) = .8;  cc.con.ub(1) = .7;
    for c = {cb, cc}
        s = solver(U, w, v, c{1});
        assert(~s.feasible && s.exitflag < 0 && isequal(size(s.action), [4 1]));
        assert(all(isnan(s.action)) && isnan(s.objective) && contains(s.info.message, 'Infeasible'));
    end
    fprintf('[PASS] 9. %d malformed inputs rejected by name, 2 infeasible cases reported.\n', size(bad, 1));

    fprintf('ALL 9 MEMBER B TEST GROUPS PASSED.\n');
    result = struct('matlabVersion', version, 'seed', 404, 'gridCases', nGrid, 'gridTied', nTied, ...
        'gridWorstError', gridErr, 'randomCases', nRand, 'worstDualGap', gap, ...
        'worstViolation', max(primal, loop), 'worstCostGiveback', giveback);
    if nargout > 0, stats = result; end
end

%% Helpers
function near(actual, expected, tol)
    assert(isequal(size(actual), size(expected)) && all(abs(actual(:) - expected(:)) <= tol), ...
        'Expected %s but got %s.', mat2str(expected, 8), mat2str(actual, 8));
end

function throws(id, f)
    try
        f();
    catch err
        assert(strcmp(err.identifier, id), 'Expected %s, got %s: %s', id, err.identifier, err.message);
        return;
    end
    error('test_B:NoError', 'Expected the error %s but none was thrown.', id);
end

function [cfg, U, v] = scalarCase(requests, last)
% One cell, one slice. The power entry is the scalar test, the share is idle.
    K = numel(requests);
    cfg.con = struct('lb', [0; 0], 'ub', [1; 1], 'Aineq', eye(2), 'bineq', [1; 1]);
    U = [requests; .5*ones(1, K)];
    v = [last; .5];
end

function [c, U, w, v] = gridCase(rs, M, N)
% Every number is an integer count of tenths, so ties are exact.
    K = randi(rs, [2 5]);
    d = 2*M*N;
    cuts = sort(randperm(rs, 9, K - 1));
    w = diff([0 cuts 10]).';
    U = randi(rs, [0 10], d, K);
    v = randi(rs, [0 10], d, 1);
    c.lb = randi(rs, [0 3], d, 1);
    c.ub = c.lb + randi(rs, [0 7], d, 1);
    c.Aineq = kron(eye(2*M), ones(1, N));
    c.bineq = c.Aineq*c.lb + randi(rs, [0 8], 2*M, 1);
end

function cfg = toUnit(c)
    cfg.con = struct('lb', c.lb/10, 'ub', c.ub/10, 'Aineq', c.Aineq, 'bineq', c.bineq/10);
end

function [best, tied] = exhaustive(c, U, w, v)
% Try every grid point of each budget block. sortrows ranks by cost, then
% movement, then x(1), x(2), ... which is exactly the promised tie rule.
    best = zeros(size(v));
    tied = false;
    for r = 1:size(c.Aineq, 1)
        j = find(c.Aineq(r, :));
        axesj = arrayfun(@(i) c.lb(i):c.ub(i), j, 'UniformOutput', false);
        P = cell(1, numel(j));
        [P{:}] = ndgrid(axesj{:});
        P = cell2mat(cellfun(@(g) g(:), P, 'UniformOutput', false));
        P = P(sum(P, 2) <= c.bineq(r), :);
        cost = zeros(size(P, 1), 1);
        for k = 1:numel(w)
            cost = cost + w(k)*sum(abs(P - U(j, k).'), 2);
        end
        ranked = sortrows([cost, sum(abs(P - v(j).'), 2), P]);
        best(j) = ranked(1, 3:end).';
        tied = tied || sum(cost == min(cost)) > 1;
    end
end

function [cfg, U, w, v] = randomCase(rs)
    M = 1 + 2*randi(rs, [0 1]);  N = randi(rs, [2 3]);  K = randi(rs, [3 6]);
    d = 2*M*N;
    U = rand(rs, d, K);
    w = .05 + rand(rs, K, 1);  w = w/sum(w);
    A = kron(eye(2*M), ones(1, N));
    lb = .25*rand(rs, d, 1);
    ub = min(1, lb + .1 + .6*rand(rs, d, 1));
    cfg = struct('M', M, 'N', N, 'K', K, 'tol', 1e-8);
    cfg.con = struct('lb', lb, 'ub', ub, 'Aineq', A, 'bineq', A*lb + .5*rand(rs, 2*M, 1));
    v = lb;
end

function J = dualOptimum(U, w, con)
% Exact optimum from Lagrangian duality. For a price p >= 0 on one budget,
%   g(p) = -p*B + sum_j min_x ( cost_j(x) + p*x )
% never exceeds the true optimum, and its maximum equals it. g is piecewise
% linear, so only prices equal to minus a slope of some cost_j need trying.
    J = 0;
    for r = 1:size(con.Aineq, 1)
        idx = find(con.Aineq(r, :));
        prices = 0;
        pts = cell(size(idx));  cst = pts;
        for i = 1:numel(idx)
            j = idx(i);
            q = unique(min(max([con.lb(j), con.ub(j), U(j, :)], con.lb(j)), con.ub(j)));
            pts{i} = q;
            cst{i} = w.' * abs(U(j, :).' - q);
            prices = [prices, -diff(cst{i})./diff(q)]; %#ok<AGROW>
        end
        prices = prices(prices >= 0);
        g = -prices*con.bineq(r);
        for i = 1:numel(idx)
            g = g + min(cst{i}.' + pts{i}.'*prices, [], 1);
        end
        J = J + max(g);
    end
end
