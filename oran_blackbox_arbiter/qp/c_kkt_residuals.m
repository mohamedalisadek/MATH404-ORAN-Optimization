function res = c_kkt_residuals(x, b, con, lambda, mu, nu)
% C_KKT_RESIDUALS  Evaluate the four KKT conditions on the ORIGINAL unscaled Pure QP.
%   Objective: J(x) = sum_k w_k ||x - a_k||_2^2, grad = 2*(x - b), b = U_prop*w.
%   Constraints: con.Aineq*x <= con.bineq, con.lb <= x <= con.ub.

    A = double(full(con.Aineq));
    h = double(con.bineq);
    l = double(con.lb);
    r = double(con.ub);

    lambda = double(lambda(:));
    mu     = double(mu(:));
    nu     = double(nu(:));
    x      = double(x(:));
    b      = double(b(:));

    primal = max([0; l - x; x - r; A * x - h]);
    dual   = max([0; -lambda; -mu; -nu]);
    stationarity = norm(2.0 * (x - b) + A.' * lambda - mu + nu, inf);
    compVec = [lambda .* (A * x - h); mu .* (l - x); nu .* (x - r)];
    complementarity = max([0; abs(compVec)]);

    res = struct( ...
        'primal',          primal, ...
        'dual',            dual, ...
        'stationarity',    stationarity, ...
        'complementarity', complementarity, ...
        'maxResidual',     max([primal, dual, stationarity, complementarity]));
end
