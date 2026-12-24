function sol = solve_lp(U_prop, w, u_prev, cfg)
% SOLVE_LP  Closest feasible action to all proposals in weighted L1 distance.
%   sol = solve_lp(U_prop, w, u_prev, cfg) solves
%       min_x  sum_k w_k * ||x - a_k||_1
%       s.t.   con.Aineq*x <= con.bineq,  con.lb <= x <= con.ub
%   for normalized proposals a_k = U_prop(:,k) and limits con = cfg.con.
%
%   An LP can have many optimal actions, so three LPs run in order and each
%   keeps the result of the ones before it (within SLACK):
%       1. lowest disagreement      sum_k w_k * ||x - a_k||_1
%       2. least movement           ||x - u_prev||_1
%       3. fixed coordinate order   smallest x(1), then x(2), ...
%   Malformed inputs throw lp:* errors. Infeasible limits return a failed sol.

    t0 = tic;
    LP_TOL = 1e-10;    % linprog tolerances (default is 1e-7)
    SLACK = 1e-8;      % how much a later stage may give back. Keep it well above
                       % LP_TOL: with both at 1e-9, linprog sometimes called a
                       % solvable tie stage infeasible.
    [U_prop, w, u_prev, con, tol] = b_validate_inputs(U_prop, w, u_prev, cfg);
    checkTol = max(tol, 1e-7);
    [d, K] = size(U_prop);
    n = d*K;

    % Unknowns z = [x; e; h].
    %   x  action (d)
    %   e  distance from x to each proposal (d per xApp, xApp by xApp)
    %   h  distance from x to the previous action (d)
    % Each distance t = |x - a| is written as  x - t <= a  and  -x - t <= -a.
    copies = [repmat(speye(d), K, 1); speye(d)];   % x once per proposal, once for u_prev
    target = [U_prop(:); u_prev];
    I = speye(n + d);
    A = [con.Aineq, sparse(size(con.Aineq, 1), n + d); copies, -I; -copies, -I];
    b = [con.bineq; target; -target];
    lo = [con.lb; zeros(n + d, 1)];
    hi = [con.ub; inf(n + d, 1)];

    % One row per stage. In row 3 the weights d, d-1, ..., 1 give the
    % coordinate-order rule in a single LP: inside a budget block ties can only
    % trade one unit for one unit, so the earliest coordinate always shrinks first.
    goal = [zeros(1, d),  kron(w, ones(d, 1)).', zeros(1, d)
            zeros(1, d),  zeros(1, n),           ones(1, d)
            (d:-1:1) / d, zeros(1, n),           zeros(1, d)];

    info = struct('method', 'lp_linprog', 'rawExitflag', NaN, 'message', '', ...
        'tieStages', 0, 'bestCost', NaN, 'costGiveback', NaN, 'movement', NaN, ...
        'residuals', struct('primal', NaN, 'dualityGap', NaN, 'costMismatch', NaN), 'tol', tol);
    if exist('linprog', 'file') == 0
        sol = failSol(d, t0, -1, info, 'linprog not found: Optimization Toolbox is required.');
        return;
    end
    opts = optimoptions('linprog', 'Display', 'none', ...
        'ConstraintTolerance', LP_TOL, 'OptimalityTolerance', LP_TOL);

    x = nan(d, 1);
    exitflag = 1;
    message = 'Solved and verified.';
    for stage = 1:3
        [z, val, flag, out, dual] = linprog(goal(stage, :).', A, b, [], [], lo, hi, opts);
        if stage == 1
            info.rawExitflag = flag;
        end
        if flag ~= 1 || isempty(z) || any(~isfinite(z))
            if stage == 1
                sol = failSol(d, t0, min(flag, 0), info, whyFailed(con, out));
                return;
            end
            % The earlier action is still optimal, only the tie rule is unfinished.
            exitflag = 0;
            message = sprintf('Optimal cost reached, but tie stage %d stopped (linprog flag %d).', stage, flag);
            break;
        end
        x = z(1:d);
        info.tieStages = stage;
        if stage == 1
            info.bestCost = val;
            info.residuals.costMismatch = abs(lp_cost(x, U_prop, w) - val);
            % Strong duality: at an optimum the dual value equals the cost.
            dualValue = lo.'*dual.lower - con.ub.'*dual.upper(1:d) - b.'*dual.ineqlin;
            info.residuals.dualityGap = abs(val - dualValue);
        end
        A = [A; goal(stage, :)];  %#ok<AGROW> keep this stage's result
        b = [b; val + SLACK];     %#ok<AGROW>
    end

    % Check the final action without trusting the solver.
    J = lp_cost(x, U_prop, w);
    info.costGiveback = J - info.bestCost;
    info.movement = sum(abs(x - u_prev));
    info.residuals.primal = max([0; con.lb - x; x - con.ub; con.Aineq*x - con.bineq]);
    r = info.residuals;
    worst = max([r.primal, r.dualityGap, r.costMismatch, info.costGiveback]);
    if worst > checkTol
        sol = failSol(d, t0, -3, info, sprintf('Verification failed: worst residual %.3e exceeds %.1e.', worst, checkTol));
        return;
    end

    info.message = message;
    sol = struct('action', x, 'objective', J, 'runtime_ms', toc(t0)*1000, ...
        'feasible', true, 'exitflag', exitflag, 'admission', [], 'info', info);
end

function sol = failSol(d, t0, exitflag, info, message)
    info.message = message;
    sol = struct('action', nan(d, 1), 'objective', NaN, 'runtime_ms', toc(t0)*1000, ...
        'feasible', false, 'exitflag', exitflag, 'admission', [], 'info', info);
end

function message = whyFailed(con, out)
    j = find(con.lb > con.ub, 1);
    r = find(con.Aineq*con.lb > con.bineq, 1);
    if ~isempty(j)
        message = sprintf('Infeasible: lb exceeds ub at coordinate %d.', j);
    elseif ~isempty(r)
        message = sprintf('Infeasible: the lower limits alone exceed budget row %d.', r);
    else
        message = strtrim(out.message);
    end
end
