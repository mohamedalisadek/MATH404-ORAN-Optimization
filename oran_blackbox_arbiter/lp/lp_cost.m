function J = lp_cost(x, U_prop, w)
% LP_COST  Weighted absolute disagreement J = sum_k w_k * ||x - a_k||_1.
%   x is d x 1, U_prop is d x K (one proposal per column), w is K x 1.
%   Uses no solver, so it can check the value that linprog reports.

    J = sum(abs(x - U_prop), 1) * w;
end
