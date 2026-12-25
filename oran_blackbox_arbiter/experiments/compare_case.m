function r = compare_case(cfg, solver, trace, w, u0, fault)
% COMPARE_CASE  One closed-loop run with an optional one-step fault.
%   r = compare_case(cfg, solver, trace, w, u0, fault) follows the step order
%   of core/run_case: limits around the last executed action, proposals,
%   fault, solver, independent check, radio model. fault is [] or a struct
%   with xapp, start and value: at step start every request of that xApp is
%   replaced by value (1 asks for everything, 0 for nothing). run_case only
%   offers the first kind, so this loop exists to add the second.
%
%   r.outside is the mean distance per coordinate, at the fault step, by which
%   the action lies outside the range of the healthy requests. r.budgetActive
%   says whether a budget was fully used at that step.
%   Errors comparison:SolverFailed instead of falling back.

    T = numel(trace);
    d = numel(u0);
    r = struct('X', zeros(d, T), 'served', zeros(T, 1), 'demand', zeros(T, 1), ...
        'energy', zeros(T, 1), 'jain', zeros(T, 1), 'allocated', zeros(T, 1), ...
        'movement', zeros(T, 1), 'outside', NaN, 'budgetActive', false);
    x = u0;
    for t = 1:T
        last = x;
        cfg.con = build_constraints(last, cfg);
        U = propose_actions(trace(t), last, cfg);
        isFault = ~isempty(fault) && t == fault.start;
        if isFault
            U(:, fault.xapp) = fault.value;
        end
        sol = solver(U, w, last, cfg);
        if ~sol.feasible || sol.exitflag ~= 1 || ~check_action(sol.action, cfg.con, cfg.tol)
            error('comparison:SolverFailed', 'Step %d: %s', t, sol.info.message);
        end
        x = sol.action;
        if isFault
            healthy = U(:, setdiff(1:size(U, 2), fault.xapp));
            above = max(0, x - max(healthy, [], 2));
            below = max(0, min(healthy, [], 2) - x);
            r.outside = sum(above + below)/d;
            r.budgetActive = any(cfg.con.Aineq*x > cfg.con.bineq - 1e-6);
        end
        kpi = evaluate_radio(to_physical(x, cfg), trace(t), cfg);
        r.X(:, t) = x;
        r.served(t) = sum(kpi.served_bps);
        r.demand(t) = sum(trace(t).demand_bps);
        r.energy(t) = kpi.energy_J;
        r.jain(t) = kpi.jain;
        r.allocated(t) = mean(kpi.allocatedShare);
        r.movement(t) = sum(abs(x - last))/d;
    end
end
