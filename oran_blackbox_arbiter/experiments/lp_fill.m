function sol = lp_fill(U_prop, w, u_prev, cfg)
% LP_FILL  LP action with the unassigned bandwidth handed out in proportion.
%   Diagnostic variant, not the LP optimum: it asks how much of the LP's lower
%   throughput comes from bandwidth that it leaves unassigned. The power half
%   is unchanged. The robustness theorem does not cover this action.

    sol = solve_lp_price(U_prop, w, u_prev, cfg);
    if ~sol.feasible
        return;
    end
    x = sol.action;
    con = cfg.con;
    M = numel(con.bineq)/2;
    for r = M+1:2*M
        j = find(con.Aineq(r, :));
        x(j) = min(x(j)*con.bineq(r)/sum(x(j)), con.ub(j));
    end
    sol.action = x;
    sol.objective = lp_cost(x, U_prop, w);
    sol.info.method = 'lp_fill';
    sol.info.message = 'LP action with unassigned bandwidth filled.';
end
