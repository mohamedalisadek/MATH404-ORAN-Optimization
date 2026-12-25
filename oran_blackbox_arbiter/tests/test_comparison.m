function test_comparison()
% TEST_COMPARISON  Tests of the supplementary comparison (experiments/).
%   From the project root:  addpath('tests'); test_comparison
%   Needs the Optimization Toolbox for the comparison with solve_lp.

    root = fileparts(fileparts(mfilename('fullpath')));
    for name = {'core', 'lp', 'qp', 'radio', 'tests', 'experiments'}
        addpath(fullfile(root, name{1}));
    end

    %% 1. The price solver passes every Member B test
    test_B(@solve_lp_price);
    fprintf('[PASS] C1. solve_lp_price passes all nine test_B groups.\n');

    %% 2. Both LP solvers agree on random problems, and prices behave
    rs = RandStream('mt19937ar', 'Seed', 2026);
    gap = [0 0];
    for t = 1:60
        [cfg, w, v] = default_config(1 + 2*mod(t, 2), 3 + 3*mod(t, 3), 1);
        cfg.con = build_constraints(v, cfg);
        U = rand(rs, numel(v), numel(w));
        a = solve_lp(U, w, v, cfg);
        b = solve_lp_price(U, w, v, cfg);
        gap = max(gap, [norm(a.action - b.action, inf), abs(a.objective - b.objective)]);
        slack = cfg.con.bineq - cfg.con.Aineq*b.action;
        assert(all(b.info.price >= 0) && max(abs(b.info.price.*slack)) < 1e-9);
    end
    assert(gap(1) < 1e-4 && gap(2) < 1e-7);    % solve_lp keeps a 1e-8 tie slack
    [cfg, U, w, v] = b_reference_case();
    U(3,:) = .65;  U(4,:) = .50;               % everyone wants 115% of the bandwidth
    s = solve_lp_price(U, w, v, cfg);
    assert(norm(s.info.price - [0; 1]) < 1e-12);
    fprintf('[PASS] C2. Agrees with solve_lp (action %.1e, cost %.1e); prices are complementary.\n', gap);

    %% 3. The comparison loop repeats run_case exactly
    [cfg, w, u0] = default_config(3, 3, 24);
    cfg.radio.scenario = 'congestion';
    trace = make_trace(cfg, 7);
    fault = struct('kind', 'spike', 'xapp', 2, 'start', 12, 'rate', 0);
    for solver = {@solve_lp_price, @solve_kkt}
        for f = {[], fault}
            here = f{1};
            if ~isempty(here), here = struct('xapp', 2, 'start', 12, 'value', 1); end
            ref = run_case(cfg, solver{1}, trace, w, u0, f{1}, struct());
            r = compare_case(cfg, solver{1}, trace, w, u0, here);
            assert(isequal(r.X, ref.X) && isequal(r.served, ref.rows.served_bps_total));
        end
    end
    fprintf('[PASS] C3. compare_case matches run_case exactly, clean and with a spike.\n');

    %% 4. Distance outside the healthy range
    cfg = default_config(1, 3, 1);
    fixed = @(x) @(U, w, v, c) struct('action', x, 'exitflag', 1, 'feasible', true, ...
        'info', struct('message', ''));
    fault = struct('xapp', 2, 'start', 1, 'value', 1);
    U = propose_actions(trace(1), u0, setfield(default_config(3, 3, 1), 'radio', cfg.radio)); %#ok<SFLD>
    trace1 = struct('demand_bps', trace(1).demand_bps(1:2), 'gain', trace(1).gain(1:2, 1));
    x = [.6; .4; .5; .4];
    healthy = U([1 2 7 8], [1 3]);
    expected = sum(max(0, x - max(healthy, [], 2)) + max(0, min(healthy, [], 2) - x))/4;
    r = compare_case(cfg, fixed(x), trace1, w, [.6; .4; .55; .45], fault);
    assert(expected > 0 && abs(r.outside - expected) < 1e-12 && ~r.budgetActive);
    fprintf('[PASS] C4. Distance outside the healthy range matches a direct calculation.\n');

    %% 5. Fill and the literature rules do what their names say
    [cfg, U, w, v] = b_reference_case();
    cfg = setfield(cfg, 'M', 1); %#ok<SFLD>
    s = lp_fill(U, w, v, cfg);
    assert(norm(s.action - [.4; .2; .625; .375]) < 1e-12);       % .5 and .3 scaled to sum to 1
    s = simple_rule('energy_first', U, w, v, cfg);
    assert(norm(s.action - U(:, 2)) < 1e-12);
    s = simple_rule('exclude_energy', U, w, v, cfg);
    assert(norm(s.action - (.4*U(:, 1) + .25*U(:, 3))/.65) < 1e-9);
    s = simple_rule('hold_default', U, w, v, cfg);
    assert(norm(s.action - [.6; .4; .55; .45]) < 1e-12);
    try
        simple_rule('nonsense', U, w, v, cfg);
        error('test:NoError', 'Unknown rule accepted.');
    catch err
        assert(strcmp(err.identifier, 'comparison:UnknownRule'));
    end
    fprintf('[PASS] C5. Bandwidth fill and literature rules.\n');
    fprintf('ALL 5 COMPARISON TEST GROUPS PASSED.\n');
end
