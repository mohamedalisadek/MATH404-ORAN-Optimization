function stats = test_C()
% TEST_C  Standalone acceptance & cross-validation suite for Member C (Pure QP + KKT).
%   Runs cleanly from MATLAB project root with:
%       addpath('qp','tests'); test_C
%   No dependency on A, B, or D. Preserves original 5-group equivalence checks
%   and distinguishes malformed programming inputs from well-formed infeasibility.

    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(fullfile(root, 'qp'), fullfile(root, 'tests'));

    hasQuadprog = (exist('quadprog', 'file') ~= 0);
    if ~hasQuadprog
        warning('test_C:NoQuadprog', ...
            'Optimization Toolbox quadprog unavailable; cross-check marked INCOMPLETE.');
    end

    % Tolerances (explicitly declared before inspection)
    actTol  = 1e-6;
    kktTol  = 1e-8;
    handTol = 1e-9;

    fprintf('=== Member C Pure-QP + Analytical KKT Verification (MATLAB %s) ===\n', version);

    %% 1. Deterministic hand-checkable block & full-solver cases (Section 6.1)
    % (a) Active budget: b=(.65,.50), l=(0,0), r=(1,1), B=1 -> (.575,.425), theta=.075
    c_act = struct('lb', [0;0], 'ub', [1;1], 'Aineq', [1 1], 'bineq', 1);
    [x1, info1] = project_blocks([0.65; 0.50], c_act, 1e-10);
    assert(info1.converged && info1.feasible);
    assert(norm(x1 - [0.575; 0.425], inf) < handTol);
    assert(abs(info1.theta - 0.075) < 1e-9);
    sol1 = embedBlockSolve([0.65; 0.50], [0; 0], [1; 1], 1.0, false);
    assert(norm(sol1.kkt.action(1:2) - [0.575; 0.425], inf) < actTol);
    assert(abs(sol1.kkt.info.lambda(1) - 0.15) < 1e-8);
    assert(norm(sol1.kkt.info.mu(1:2), inf) < handTol && norm(sol1.kkt.info.nu(1:2), inf) < handTol);

    % (b) Budget + lower bound: b=(.65,.50), l=(.60,0), r=(1,1), B=1 -> (.60,.40), theta=.10
    c_lb = struct('lb', [0.60;0], 'ub', [1;1], 'Aineq', [1 1], 'bineq', 1);
    [x2, info2] = project_blocks([0.65; 0.50], c_lb, 1e-10);
    assert(info2.converged && norm(x2 - [0.60; 0.40], inf) < handTol);
    assert(abs(info2.theta - 0.10) < 1e-9);
    sol2 = embedBlockSolve([0.65; 0.50], [0.60; 0], [1; 1], 1.0, false);
    assert(abs(sol2.kkt.info.lambda(1) - 0.20) < 1e-8);
    assert(norm(sol2.kkt.info.mu(1:2) - [0.10; 0], inf) < 1e-8);
    assert(norm(sol2.kkt.info.nu(1:2), inf) < handTol);

    % (c) Upper bound only, budget slack: b=(.90,.20), l=(0,0), r=(.70,1), B=1 -> (.70,.20)
    c_ub = struct('lb', [0;0], 'ub', [0.70;1], 'Aineq', [1 1], 'bineq', 1);
    [x3, info3] = project_blocks([0.90; 0.20], c_ub, 1e-10);
    assert(info3.converged && norm(x3 - [0.70; 0.20], inf) < handTol && info3.theta == 0);

    % (d) Flat multiplier interval: b=(1,.30), l=(0,.20), r=(.60,1), B=.80 -> (.60,.20)
    c_flat = struct('lb', [0;0.20], 'ub', [0.60;1], 'Aineq', [1 1], 'bineq', 0.80);
    [x4, info4] = project_blocks([1.0; 0.30], c_flat, 1e-10);
    assert(info4.converged && norm(x4 - [0.60; 0.20], inf) < handTol);
    assert(info4.theta >= 0.1 - 1e-8 && info4.theta <= 0.4 + 1e-8);

    % (e) 3D block budget + upper bound: b=(.95,.80,.60), l=(0,.10,.10), r=(.20,1,1), B=1 -> (.20,.50,.30)
    c_3d = struct('lb', [0;0.10;0.10], 'ub', [0.20;1;1], 'Aineq', [1 1 1], 'bineq', 1);
    [x5, info5] = project_blocks([0.95; 0.80; 0.60], c_3d, 1e-10);
    assert(info5.converged && norm(x5 - [0.20; 0.50; 0.30], inf) < handTol && abs(info5.theta - 0.3) < 1e-8);

    % (f) Fixed coordinate (zero slew): b=(.90,.70), l=(.40,0), r=(.40,.80), B=1 -> (.40,.60)
    c_fix = struct('lb', [0.40;0], 'ub', [0.40;0.80], 'Aineq', [1 1], 'bineq', 1);
    [x6, info6] = project_blocks([0.90; 0.70], c_fix, 1e-10);
    assert(info6.converged && norm(x6 - [0.40; 0.60], inf) < handTol);

    % (g) Tied bound sources + lifted original 5-group certificate check
    L_tie = [0.20; 0; 0.15; 0.20]; U_tie = [1; 0.80; 1; 1];
    v_tie = [0.40; 0.60; 0.50; 0.50]; d_tie = [0.20; 0.20; 0.35; 0.35];
    [cfg_tie, U_tie_p, w_tie, u_tie] = buildSyntheticCaseFromBox( ...
        [0.10; 0.90; 0.40; 0.40], L_tie, U_tie, v_tie, d_tie, [1; 1]);
    sol_tie_kkt = solve_kkt(U_tie_p, w_tie, u_tie, cfg_tie);
    assert(sol_tie_kkt.feasible && sol_tie_kkt.exitflag == 1);
    assert(norm(sol_tie_kkt.action(1:2) - [0.20; 0.80], inf) < actTol);
    assert(abs(sol_tie_kkt.info.lambda(1)) < handTol);
    origTieRes = checkLiftedOriginalKKT(sol_tie_kkt, L_tie, U_tie, v_tie, d_tie, cfg_tie.con.Aineq, cfg_tie.con.bineq);
    assert(origTieRes.maxResidual < kktTol);

    fprintf('[PASS] 1. All 7 deterministic corner/block cases & tied lifted certificate passed.\n');

    %% 2. Shared Pure-QP regression fixture, uniform-mean equivalence, legacy rho, cell-major order
    [cfg_ref, U_ref, w_ref, v_ref, L_ref, U_ref_b, d_ref] = getPureQpReferenceFixture();
    sol_ref_kkt = solve_kkt(U_ref, w_ref, v_ref, cfg_ref);
    assert(sol_ref_kkt.feasible && sol_ref_kkt.exitflag == 1 && isempty(sol_ref_kkt.admission));
    assert(norm(sol_ref_kkt.action - [0.57; 0.35; 0.595; 0.335], inf) < actTol);
    assert(abs(sol_ref_kkt.objective - 0.25135) < handTol);
    assert(sol_ref_kkt.info.kktResiduals.maxResidual < kktTol);
    origRefRes = checkLiftedOriginalKKT(sol_ref_kkt, L_ref, U_ref_b, v_ref, d_ref, cfg_ref.con.Aineq, cfg_ref.con.bineq);
    assert(origRefRes.maxResidual < kktTol);

    if hasQuadprog
        sol_ref_qp = solve_qp(U_ref, w_ref, v_ref, cfg_ref);
        assert(sol_ref_qp.feasible && sol_ref_qp.exitflag == 1 && isempty(sol_ref_qp.admission));
        assert(norm(sol_ref_qp.action - sol_ref_kkt.action, inf) < actTol);
        assert(abs(sol_ref_qp.objective - 0.25135) < handTol);
        assert(sol_ref_qp.info.kktResiduals.maxResidual < kktTol);
    end

    % Projected unweighted average == Pure QP at uniform positive weights
    w_unif = ones(cfg_ref.K, 1) / cfg_ref.K;
    U_over = [0.95 0.85 0.70; 0.60 0.50 0.40; 0.75 0.65 0.55; 0.55 0.45 0.40];
    [x_avg_proj, info_avg] = project_blocks(mean(U_over, 2), cfg_ref.con, cfg_ref.tol);
    assert(info_avg.converged);
    sol_unif_kkt = solve_kkt(U_over, w_unif, v_ref, cfg_ref);
    assert(norm(x_avg_proj - sol_unif_kkt.action, inf) < handTol);
    % Nonfeasible proposals: joint budgets bind so raw weighted mean is not feasible
    assert(sum(mean(U_over(1:2,:), 2)) > cfg_ref.con.bineq(1));
    assert(max(cfg_ref.con.Aineq * sol_unif_kkt.action - cfg_ref.con.bineq) <= 1e-10);

    % Legacy nonzero cfg.rho and legacy struct cfg.tol must NOT change Pure QP result
    cfg_leg = cfg_ref;
    cfg_leg.rho = 0.20;
    cfg_leg.tol = struct('kkt', 1e-9, 'bisect_it', 55);
    sol_leg_kkt = solve_kkt(U_over, w_unif, v_ref, cfg_leg);
    assert(norm(sol_leg_kkt.action - sol_unif_kkt.action, inf) < 1e-12);
    assert(abs(sol_leg_kkt.objective - sol_unif_kkt.objective) < 1e-12);
    assert(sol_leg_kkt.info.rhoIgnored == 0.20 && sol_leg_kkt.info.legacyTolIgnored);
    if hasQuadprog
        sol_leg_qp = solve_qp(U_over, w_unif, v_ref, cfg_leg);
        assert(norm(sol_leg_qp.action - sol_unif_kkt.action, inf) < actTol);
        assert(abs(sol_leg_qp.objective - sol_unif_kkt.objective) < actTol);
    end

    % Exact equality at zero multiplier (sum(clip(b,l,r)) == B)
    c_eq0 = struct('lb', [0;0], 'ub', [1;1], 'Aineq', [1 1], 'bineq', 1.0);
    [x_eq0, info_eq0] = project_blocks([0.60; 0.40], c_eq0, 1e-10);
    assert(info_eq0.converged && norm(x_eq0 - [0.60; 0.40], inf) < handTol && info_eq0.theta == 0);

    fprintf('[PASS] 2. Reference fixture (x=[.57;.35;.595;.335], J=.25135), uniform-mean, legacy rho/tol & zero-theta equality passed.\n');

    %% 3. Seeded random 1-cell and 3-cell cross-validation (>= 80 cases, Section 6.2)
    % Warm-up once before timing
    if hasQuadprog
        solve_qp(U_ref, w_ref, v_ref, cfg_ref);
    end
    solve_kkt(U_ref, w_ref, v_ref, cfg_ref);

    seed = 20261223;
    stream = RandStream('mt19937ar', 'Seed', seed);
    nRand = 80;
    nOrigSubset = 15;

    rows = struct('caseId', {}, 'M', {}, 'N', {}, 'K', {}, ...
        'xDiffInf', {}, 'objDiff', {}, 'kktMaxRes', {}, 'qpMaxRes', {}, ...
        'origQpDiff', {}, 'origKktMaxRes', {}, 'kktMs', {}, 'qpMs', {}, 'status', {});

    for t = 1:nRand
        if mod(t - 1, 2) == 0, M = 1; else, M = 3; end
        if mod(t - 1, 4) < 2, N = 2; else, N = 3; end
        q = M * N; d = 2 * q; K = 3 + mod(t - 1, 4);

        A = zeros(2 * M, d);
        for m = 1:M
            ip = (m - 1) * N + (1:N);
            is = q + ip;
            A(m, ip) = 1;
            A(M + m, is) = 1;
        end
        B_p = 0.6 * N;
        h = [B_p * ones(M, 1); ones(M, 1)];
        L = [zeros(q, 1); 0.1 * ones(q, 1)];
        U_b = ones(d, 1);

        % Generate feasible prior action v strictly inside static bounds & budgets
        v = zeros(d, 1);
        for rIdx = 1:(2 * M)
            idx = find(A(rIdx, :) == 1);
            raw = 0.05 + 0.95 * rand(stream, N, 1);
            spare = min(h(rIdx) - sum(L(idx)), min(1.0 - L(idx))) * (0.1 + 0.89 * rand(stream));
            v(idx) = L(idx) + spare * raw / sum(raw);
        end
        delta = 0.05 + 0.55 * rand(stream, d, 1);
        U_p = rand(stream, d, K);
        w_t = rand(stream, K, 1) + 0.01;
        w_t = w_t / sum(w_t);

        cfg_t = struct('M', M, 'N', N, 'K', K, 'T', 1, 'dt_s', 0.1, ...
            'tol', 1e-9, 'enableMILP', false);
        cfg_t.con = struct('lb', max(L, v - delta), 'ub', min(U_b, v + delta), ...
            'Aineq', A, 'bineq', h);

        sk = solve_kkt(U_p, w_t, v, cfg_t);
        assert(sk.feasible && sk.exitflag == 1 && isempty(sk.admission));
        assert(isequal(size(sk.action), [d, 1]) && all(isfinite(sk.action)));
        assert(sk.info.kktResiduals.maxResidual < kktTol);

        % Lifted original 5-group KKT certificate check
        origRes = checkLiftedOriginalKKT(sk, L, U_b, v, delta, A, h);
        assert(origRes.maxResidual < kktTol);

        xDiff = NaN; oDiff = NaN; qpRes = NaN; qpMs = NaN; origQpDiff = NaN;
        if hasQuadprog
            sq = solve_qp(U_p, w_t, v, cfg_t);
            assert(sq.feasible && sq.exitflag == 1 && isempty(sq.admission));
            assert(sq.info.kktResiduals.maxResidual < kktTol);

            xDiff = norm(sq.action - sk.action, inf);
            oDiff = abs(sq.objective - sk.objective);
            qpRes = sq.info.kktResiduals.maxResidual;
            qpMs  = sq.runtime_ms;

            assert(xDiff < actTol, 'Case %d: QP/KKT action diff %.3e', t, xDiff);
            assert(oDiff < actTol, 'Case %d: QP/KKT obj diff %.3e', t, oDiff);

            % Expanded original-inequality quadprog check (G*x <= c, no separate lb/ub)
            if t <= nOrigSubset
                [xOrig, JOrig] = solveExpandedOriginalQP(U_p, w_t, L, U_b, v, delta, A, h);
                origQpDiff = norm(xOrig - sk.action, inf);
                assert(origQpDiff < actTol, 'Case %d: expanded original QP diff %.3e', t, origQpDiff);
                assert(abs(JOrig - sk.objective) < actTol);
            end
        end

        rows(end + 1) = struct( ... %#ok<AGROW>
            'caseId',        sprintf('random_%02d_M%d_N%d', t, M, N), ...
            'M',             M, ...
            'N',             N, ...
            'K',             K, ...
            'xDiffInf',      xDiff, ...
            'objDiff',       oDiff, ...
            'kktMaxRes',     sk.info.kktResiduals.maxResidual, ...
            'qpMaxRes',      qpRes, ...
            'origQpDiff',    origQpDiff, ...
            'origKktMaxRes', origRes.maxResidual, ...
            'kktMs',         sk.runtime_ms, ...
            'qpMs',          qpMs, ...
            'status',        'PASS');
    end

    maxKktRes     = max([rows.kktMaxRes]);
    maxOrigKktRes = max([rows.origKktMaxRes]);
    kktTimes      = [rows.kktMs];
    if hasQuadprog
        maxXDiff  = max([rows.xDiffInf]);
        maxODiff  = max([rows.objDiff]);
        maxQpRes  = max([rows.qpMaxRes]);
        maxOrigQp = max([rows.origQpDiff]);
        qpTimes   = [rows.qpMs];
        fprintf(['[PASS] 3. %d/%d random multi-cell cases passed (seed %d): ' ...
                 'max|QP-KKT|=%.3e, max|dJ|=%.3e, maxKKT=%.3e, maxOrigKKT=%.3e.\n'], ...
            nRand, nRand, seed, maxXDiff, maxODiff, maxKktRes, maxOrigKktRes);
        fprintf('          Expanded original G*x<=c check (%d cases): max|xOrig-xKKT|=%.3e.\n', ...
            nOrigSubset, maxOrigQp);
        fprintf('          Runtime ms (KKT med=%.3f p95=%.3f max=%.3f | quadprog med=%.3f p95=%.3f max=%.3f).\n', ...
            median(kktTimes), prctileSimple(kktTimes, 95), max(kktTimes), ...
            median(qpTimes),  prctileSimple(qpTimes, 95),  max(qpTimes));
    else
        maxXDiff = NaN; maxODiff = NaN; maxQpRes = NaN; maxOrigQp = NaN; qpTimes = nan(1, nRand);
        fprintf('[PARTIAL] 3. Analytical %d cases passed (maxKKT=%.3e, maxOrigKKT=%.3e); quadprog unavailable.\n', ...
            nRand, maxKktRes, maxOrigKktRes);
    end

    %% 4. Contract, malformed-input, and well-formed infeasibility tests (Section 6.3)
    % (a) Well-formed infeasibility must return feasible=false, NaN action, exitflag < 0
    cfg_inf1 = cfg_ref; cfg_inf1.con.lb = [0.80; 0; 0.20; 0.20]; cfg_inf1.con.ub = [0.70; 0.88; 0.90; 0.80];
    si1 = solve_kkt(U_ref, w_ref, v_ref, cfg_inf1);
    assert(~si1.feasible && si1.exitflag < 0 && all(isnan(si1.action)) && isnan(si1.objective) && isempty(si1.admission));

    cfg_inf2 = cfg_ref; cfg_inf2.con.lb = [0.70; 0.70; 0.20; 0.20]; % 0.70 + 0.70 = 1.40 > 1.20
    si2 = solve_kkt(U_ref, w_ref, v_ref, cfg_inf2);
    assert(~si2.feasible && si2.exitflag < 0 && all(isnan(si2.action)) && isnan(si2.objective));

    [xp_inf, ip_inf] = project_blocks([0.5; 0.5], struct('lb',[0.6;0.6],'ub',[1;1],'Aineq',[1 1],'bineq',1), 1e-8);
    assert(~ip_inf.converged && ~ip_inf.feasible && all(isnan(xp_inf)));

    if hasQuadprog
        sqi1 = solve_qp(U_ref, w_ref, v_ref, cfg_inf1);
        sqi2 = solve_qp(U_ref, w_ref, v_ref, cfg_inf2);
        assert(~sqi1.feasible && sqi1.exitflag < 0 && all(isnan(sqi1.action)) && isnan(sqi1.objective));
        assert(~sqi2.feasible && sqi2.exitflag < 0 && all(isnan(sqi2.action)) && isnan(sqi2.objective));
    end

    % (b) Malformed inputs must throw explicit named errors
    solversToTest = {@solve_kkt};
    if hasQuadprog, solversToTest{end+1} = @solve_qp; end %#ok<AGROW>
    for sIdx = 1:numel(solversToTest)
        fn = solversToTest{sIdx};
        mustFail(@() fn(NaN(4, 3), w_ref, v_ref, cfg_ref), 'qp:InvalidProposals');
        U_bad = U_ref; U_bad(1,1) = 1.2;
        mustFail(@() fn(U_bad, w_ref, v_ref, cfg_ref), 'qp:ProposalsOutOfRange');
        U_neg = U_ref; U_neg(2,2) = -0.05;
        mustFail(@() fn(U_neg, w_ref, v_ref, cfg_ref), 'qp:ProposalsOutOfRange');
        mustFail(@() fn(U_ref, [0.5; 0.5; 0], v_ref, cfg_ref), 'qp:NonPositiveWeights');
        mustFail(@() fn(U_ref, [0.5; 0.3; 0.3], v_ref, cfg_ref), 'qp:WeightsDoNotSumToOne');
        mustFail(@() fn(U_ref, w_ref, [1.5; 0.4; 0.5; 0.4], cfg_ref), 'qp:PrevActionOutOfRange');
        mustFail(@() fn(U_ref, w_ref, v_ref(1:3), cfg_ref), 'qp:InvalidPrevAction');

        cfg_ovl = cfg_ref; cfg_ovl.con.Aineq = [1 1 1 0; 0 0 0 1];
        mustFail(@() fn(U_ref, w_ref, v_ref, cfg_ovl), 'qp:InvalidCellMajorLayout');
        cfg_ovl2 = cfg_ref; cfg_ovl2.con.Aineq = [1 1 0 0; 0 1 1 1];
        mustFail(@() fn(U_ref, w_ref, v_ref, cfg_ovl2), 'qp:InvalidPartition');
        cfg_nb = cfg_ref; cfg_nb.con.Aineq = [1 2 0 0; 0 0 1 1];
        mustFail(@() fn(U_ref, w_ref, v_ref, cfg_nb), 'qp:NonBinaryAineq');
        cfg_bt = cfg_ref; cfg_bt.tol = -1;
        mustFail(@() fn(U_ref, w_ref, v_ref, cfg_bt), 'qp:InvalidTolerance');
    end

    mustFail(@() project_blocks([NaN; 0.5], c_act, 1e-8), 'project_blocks:InvalidTarget');
    mustFail(@() project_blocks([0.5; 0.5], struct('lb',[0;0],'ub',[1;1],'Aineq',[1 0],'bineq',1), 1e-8), 'project_blocks:InvalidPartition');
    mustFail(@() project_blocks([0.5; 0.5], struct('lb',[0;0],'ub',[1;1],'Aineq',[1 2],'bineq',1), 1e-8), 'project_blocks:NonBinaryAineq');

    fprintf('[PASS] 4. All contract, malformed-input, and infeasibility tests passed.\n');
    if hasQuadprog
        fprintf('ALL MEMBER C TESTS PASSED (8 corner/fixture + %d random cases).\n', nRand);
    else
        fprintf('MEMBER C ANALYTICAL TESTS PASSED, CROSS-CHECK INCOMPLETE (quadprog missing).\n');
    end

    stats = struct( ...
        'matlabVersion', version, ...
        'hasQuadprog',   hasQuadprog, ...
        'seed',          seed, ...
        'nRandomCases',  nRand, ...
        'nOrigSubset',   nOrigSubset, ...
        'maxXDiff',      maxXDiff, ...
        'maxODiff',      maxODiff, ...
        'maxKktRes',     maxKktRes, ...
        'maxQpRes',      maxQpRes, ...
        'maxOrigQp',     maxOrigQp, ...
        'maxOrigKktRes', maxOrigKktRes, ...
        'kktTimesMs',    kktTimes, ...
        'qpTimesMs',     qpTimes, ...
        'rows',          rows);
end

%% =========================================================================
%  Local test helpers (no external dependencies)
% ==========================================================================
function [cfg, U_p, w, v, L, U_b, delta] = getPureQpReferenceFixture()
    cfg = struct('M', 1, 'N', 2, 'K', 3, 'T', 1, 'dt_s', 0.1, ...
        'Pmin_W', 5, 'Pmax_W', 30, 'Ptot_W', 40, 'sMin', [0.15; 0.20], ...
        'dp_W', 12, 'ds', 0.35, 'rho', 0, 'tol', 1e-8, 'enableMILP', false);
    U_p = [1 0.2 0.4; 0.2 0.2 0.8; 0.8 0.5 0.4; 0.2 0.3 0.6];
    w   = [0.40; 0.35; 0.25];
    v   = [0.60; 0.40; 0.55; 0.45];
    L   = [0; 0; 0.15; 0.20];
    U_b = ones(4, 1);
    delta = [0.48; 0.48; 0.35; 0.35];
    cfg.con = struct( ...
        'lb',    [0.12; 0; 0.20; 0.20], ...
        'ub',    [1; 0.88; 0.90; 0.80], ...
        'Aineq', [1 1 0 0; 0 0 1 1], ...
        'bineq', [1.2; 1.0]);
end

function out = embedBlockSolve(b_blk, l_blk, u_blk, B_blk, isShareBlock)
% Embed a 2D block test into a valid 1-cell 4D layout for full-solver verification.
    if ~isShareBlock
        b = [b_blk(:); 0.5; 0.5];
        l = [l_blk(:); 0.2; 0.2];
        r = [u_blk(:); 0.8; 0.8];
        h = [B_blk; 1.0];
    else
        b = [0.5; 0.5; b_blk(:)];
        l = [0.1; 0.1; l_blk(:)];
        r = [0.9; 0.9; u_blk(:)];
        h = [1.2; B_blk];
    end
    cfg = struct('M', 1, 'N', 2, 'K', 2, 'tol', 1e-10, 'enableMILP', false);
    cfg.con = struct('lb', l, 'ub', r, 'Aineq', [1 1 0 0; 0 0 1 1], 'bineq', h);
    U_p = [b, b];
    w   = [0.6; 0.4];
    v   = 0.5 * (l + r);
    out.kkt = solve_kkt(U_p, w, v, cfg);
    assert(out.kkt.feasible && out.kkt.exitflag == 1);
end

function [cfg, U_p, w, v] = buildSyntheticCaseFromBox(b, L, U_b, v, delta, h)
    cfg = struct('M', 1, 'N', 2, 'K', 2, 'tol', 1e-10, 'enableMILP', false);
    cfg.con = struct('lb', max(L, v - delta), 'ub', min(U_b, v + delta), ...
        'Aineq', [1 1 0 0; 0 0 1 1], 'bineq', h(:));
    U_p = [b(:), b(:)];
    w   = [0.6; 0.4];
end

function origRes = checkLiftedOriginalKKT(sol, L, U_b, v, delta, A, h)
% Lift consolidated multipliers (lambda, mu, nu) to the 5-group original
% inequality system G = [-I; I; -I; I; A], c = [-L; U_b; delta-v; v+delta; h]
% and check all four KKT conditions independently.
    d = numel(sol.action);
    I = eye(d);
    G = [-I; I; -I; I; A];
    c = [-L(:); U_b(:); delta(:) - v(:); v(:) + delta(:); h(:)];

    staticLower = (L(:) >= v(:) - delta(:));
    staticUpper = (U_b(:) <= v(:) + delta(:));

    mu = sol.info.mu(:);
    nu = sol.info.nu(:);
    lam = sol.info.lambda(:);

    y = [mu .* staticLower; nu .* staticUpper; mu .* (~staticLower); nu .* (~staticUpper); lam];
    x = sol.action(:);
    b = sol.info.weightedMean(:);

    primal = max([0; G * x - c]);
    dual   = max([0; -y]);
    stat   = norm(2.0 * (x - b) + G.' * y, inf);
    comp   = max([0; abs(y .* (G * x - c))]);

    origRes = struct('primal', primal, 'dual', dual, 'stationarity', stat, ...
        'complementarity', comp, 'maxResidual', max([primal, dual, stat, comp]));
end

function [xOrig, JOrig] = solveExpandedOriginalQP(U_p, w, L, U_b, v, delta, A, h)
% Independent quadprog call using ONLY G*x <= c (no separate lb/ub arguments).
    d = size(U_p, 1);
    I = eye(d);
    G = [-I; I; -I; I; A];
    c = [-L(:); U_b(:); delta(:) - v(:); v(:) + delta(:); h(:)];
    b = U_p * w;
    H = 2.0 * speye(d);
    f = -2.0 * b;
    opts = optimoptions('quadprog', 'Display', 'off', ...
        'OptimalityTolerance', 1e-12, 'ConstraintTolerance', 1e-12, 'StepTolerance', 1e-12);
    [xOrig, ~, flag] = quadprog(H, f, G, c, [], [], [], [], [], opts);
    assert(flag > 0, 'Expanded original quadprog failed with flag=%d.', flag);
    JOrig = sum((w.') .* sum((xOrig - U_p).^2, 1));
end

function p = prctileSimple(vec, q)
    s = sort(vec(:));
    n = numel(s);
    idx = min(n, max(1, ceil((q / 100) * n)));
    p = s(idx);
end

function mustFail(fn, expectedId)
    try
        fn();
    catch ME
        if ~isempty(expectedId)
            assert(strcmp(ME.identifier, expectedId), ...
                'Expected error "%s" but got "%s" (%s).', expectedId, ME.identifier, ME.message);
        end
        return;
    end
    error('test_C:ExpectedFailure', 'Expected error "%s" was not thrown.', expectedId);
end
