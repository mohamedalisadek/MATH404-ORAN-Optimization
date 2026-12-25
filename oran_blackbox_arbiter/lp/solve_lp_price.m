function sol = solve_lp_price(U_prop, w, u_prev, cfg)
% SOLVE_LP_PRICE  Exact LP arbiter from budget prices. No toolbox needed.
%   Solves the same problem as solve_lp, with the same tie rule and the same
%   sol fields:
%       min_x  sum_k w_k * ||x - a_k||_1
%       s.t.   con.Aineq*x <= con.bineq,  con.lb <= x <= con.ub
%
%   Every budget row covers its own coordinates, so each row is solved alone.
%   Put a price p >= 0 on a budget. For a fixed price every coordinate has a
%   range of best values: its weighted median, shifted down by the price. The
%   optimal price is the smallest one whose lower range ends fit the budget.
%   Only prices equal to 1 - 2*(a partial sum of weights) can matter.
%   LP duality gives a lower bound on the cost at that price. It equals the
%   cost, which proves the action optimal (info.residuals.dualityGap).

    t0 = tic;
    [U_prop, w, u_prev, con, tol] = b_validate_inputs(U_prop, w, u_prev, cfg);
    d = size(U_prop, 1);
    R = numel(con.bineq);
    info = struct('method', 'lp_price', 'message', '', 'bestCost', NaN, ...
        'costGiveback', NaN, 'movement', NaN, 'price', zeros(R, 1), ...
        'residuals', struct('primal', NaN, 'dualityGap', NaN), 'tol', tol);

    [S, order] = sort(U_prop, 2);                  % requests in increasing order
    W = cumsum(reshape(w(order), size(S)), 2);     % and their cumulative weight
    x = zeros(d, 1);
    bound = 0;
    for r = 1:R
        j = find(con.Aineq(r, :));
        lo = con.lb(j);  hi = con.ub(j);  B = con.bineq(r);
        if any(lo > hi) || sum(lo) > B + 1e-9
            sol = failSol(d, t0, -2, info, sprintf('Infeasible limits in budget row %d.', r));
            return;
        end
        best = @(price) bestRange(S(j, :), W(j, :), lo, hi, price);

        price = 0;
        [p, q] = best(0);
        tight = sum(p) > B + 1e-12;
        if tight                                   % search the smallest price that fits
            list = unique(1 - 2*W(j, :));
            list = [reshape(list(list > 1e-12), [], 1); 1];
            first = 1;  last = numel(list);
            while first < last
                mid = floor((first + last)/2);
                if sum(best(list(mid))) <= B + 1e-12
                    last = mid;
                else
                    first = mid + 1;
                end
            end
            price = list(first);
            [p, q] = best(price);
        end
        info.price(r) = price;
        bound = bound + sum(abs(p - U_prop(j, :))*w + price*p) - price*B;

        % Every optimal action has p <= x <= q, with the budget exactly used
        % when the price is positive. Take the one closest to u_prev, then
        % shrink the first coordinates or grow the last ones to fit the budget.
        y = min(max(u_prev(j), p), q);
        extra = sum(y) - B;
        if extra > 0
            for i = 1:numel(j)
                cut = min(extra, y(i) - p(i));
                y(i) = y(i) - cut;
                extra = extra - cut;
            end
        elseif tight
            for i = numel(j):-1:1
                add = min(-extra, q(i) - y(i));
                y(i) = y(i) + add;
                extra = extra + add;
            end
        end
        x(j) = y;
    end

    J = lp_cost(x, U_prop, w);
    info.bestCost = bound;
    info.costGiveback = J - bound;
    info.movement = sum(abs(x - u_prev));
    info.residuals.dualityGap = abs(J - bound);
    info.residuals.primal = max([0; con.lb - x; x - con.ub; con.Aineq*x - con.bineq]);
    if max(info.residuals.dualityGap, info.residuals.primal) > 1e-9
        sol = failSol(d, t0, -3, info, 'Verification failed: duality gap or limit violation.');
        return;
    end
    info.message = 'Solved: the cost equals the dual bound.';
    sol = struct('action', x, 'objective', J, 'runtime_ms', toc(t0)*1000, ...
        'feasible', true, 'exitflag', 1, 'admission', [], 'info', info);
end

function [p, q] = bestRange(S, W, lo, hi, price)
% Smallest and largest minimizer of sum_k w_k*|x - a_k| + price*x on [lo, hi].
% The slope just right of x is 2*(weight at or below x) - 1 + price.
    half = (1 - price)/2;
    p = lo;
    q = hi;
    for i = 1:numel(lo)
        if half > 1e-12
            p(i) = min(max(S(i, find(W(i, :) >= half - 1e-12, 1)), lo(i)), hi(i));
        end
        q(i) = min(max(S(i, find(W(i, :) > half + 1e-12, 1)), lo(i)), hi(i));
    end
end

function sol = failSol(d, t0, exitflag, info, message)
    info.message = message;
    sol = struct('action', nan(d, 1), 'objective', NaN, 'runtime_ms', toc(t0)*1000, ...
        'feasible', false, 'exitflag', exitflag, 'admission', [], 'info', info);
end
