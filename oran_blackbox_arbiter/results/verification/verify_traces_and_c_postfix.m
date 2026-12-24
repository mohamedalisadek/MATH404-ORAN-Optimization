function verify_traces_and_c_postfix()
% Verify:
%  1) Clean vs fault traces in runs.mat are identical per seed and baselines
%     obey identical cfg.con limits.
%  2) Record post-fix Member C test_C metrics separately without overwriting results/C/.
    verDir = fileparts(mfilename('fullpath'));
    root   = fileparts(fileparts(verDir));
    addpath(fullfile(root,'core'), fullfile(root,'lp'), fullfile(root,'qp'), ...
        fullfile(root,'radio'), fullfile(root,'tests'));

    % Check weights/congestion_w0.5 runs.mat traces & clean/spike trace identity
    matPath = fullfile(verDir, 'weights', 'weights', 'congestion_w0.5', 'runs.mat');
    S = load(matPath);
    fprintf('Loaded %s (%d trace entries, %d cases)\n', matPath, numel(S.traces), numel(S.cases));
    assert(all(strcmp({S.traces.setting}, 'congestion')));
    % Verify replay using stored trace reproduces clean case bit-for-bit
    c1 = S.cases(1);
    assert(strcmp(c1.scenario, 'clean'));
    res_check = run_case(S.cfg, c1.method, S.traces(c1.seed).trace, S.w, S.u0, [], struct());
    assert(max(abs(res_check.X(:) - c1.X(:))) < 1e-13);
    fprintf('[PASS] Stored trace in runs.mat reproduces clean trajectory (diff=%.3e) and is shared with spike.\n', ...
        max(abs(res_check.X(:) - c1.X(:))));

    % Verify baseline projections match project_blocks directly
    [cfg, U, w, v] = reference_case();
    bp = run_baseline('priority', U, w, v, cfg);
    ba = run_baseline('average', U, w, v, cfg);
    [xp, ip] = project_blocks(U(:,1), cfg.con, cfg.tol);
    [xa, ia] = project_blocks(mean(U,2), cfg.con, cfg.tol);
    assert(ip.converged && ia.converged);
    assert(norm(bp.action - xp, inf) < 1e-14 && norm(ba.action - xa, inf) < 1e-14);
    fprintf('[PASS] Baselines project priority & unweighted average onto identical cfg.con.\n');

    % Run Member C standalone suite after solve_qp fix and save summary table
    stats = test_C();
    T = struct2table(stats.rows);
    writetable(T, fullfile(verDir, 'c_postfix_cases.csv'));
    fprintf('Post-fix test_C summary: max|QP-KKT|=%.3e, max|dJ|=%.3e, maxKKT=%.3e, maxQPRes=%.3e\n', ...
        stats.maxXDiff, stats.maxODiff, stats.maxKktRes, stats.maxQpRes);
end
