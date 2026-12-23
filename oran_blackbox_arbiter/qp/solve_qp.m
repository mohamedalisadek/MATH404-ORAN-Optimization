function sol = solve_qp(U_prop, w, u_prev, cfg)
% SOLVE_QP  Independent MATLAB numerical reference (quadprog) for Pure QP.
%   sol = solve_qp(U_prop, w, u_prev, cfg) solves:
%       min_{x in U_t}  sum_{k=1}^K w_k ||x - a_k||_2^2
%   in normalized coordinates using MATLAB Optimization Toolbox's quadprog.
%   Legacy cfg.rho is intentionally ignored (Pure QP only; hard slew limits
%   remain enforced via cfg.con.lb / cfg.con.ub).

    t0 = tic;
    [U_prop, w, ~, con, tol, mFlags] = c_validate_inputs(U_prop, w, u_prev, cfg);
    d = mFlags.d;

    % Explicit pre-check for well-formed infeasible constraints
    feasTol = 1e-12;
    if any(con.lb > con.ub + feasTol)
        sol = failSol(d, toc(t0)*1000, -2, NaN, 'Infeasible constraint set: cfg.con.lb exceeds cfg.con.ub.', mFlags);
        return;
    end
    for rIdx = 1:size(con.Aineq, 1)
        idx = con.Aineq(rIdx, :) == 1;
        if sum(con.lb(idx)) > con.bineq(rIdx) + feasTol
            sol = failSol(d, toc(t0)*1000, -2, NaN, ...
                sprintf('Infeasible constraint set: sum(lb) exceeds bineq in block %d.', rIdx), mFlags);
            return;
        end
    end

    % Verify Optimization Toolbox quadprog is available (never silently fall back)
    if exist('quadprog', 'file') == 0
        sol = failSol(d, toc(t0)*1000, -1, NaN, ...
            'Optimization Toolbox quadprog is unavailable; cannot run numerical reference.', mFlags);
        return;
    end

    b = U_prop * w;
    H = 2.0 * speye(d);
    f = -2.0 * b;

    optsArgs = {'Display', 'off'};
    usedOpts = struct('Display', 'off');
    try
        opts = optimoptions('quadprog', 'Display', 'off', ...
            'OptimalityTolerance', 1e-12, 'ConstraintTolerance', 1e-12, 'StepTolerance', 1e-12);
        usedOpts.OptimalityTolerance = 1e-12;
        usedOpts.ConstraintTolerance = 1e-12;
        usedOpts.StepTolerance       = 1e-12;
    catch
        try
            opts = optimoptions('quadprog', optsArgs{:});
        catch ME
            sol = failSol(d, toc(t0)*1000, -1, NaN, ...
                sprintf('Failed to construct quadprog options: %s', ME.message), mFlags);
            return;
        end
    end

    try
        [x, fval, rawflag, output, lambdaQP] = quadprog(H, f, con.Aineq, con.bineq, [], [], con.lb, con.ub, [], opts);
    catch ME
        sol = failSol(d, toc(t0)*1000, -1, NaN, ...
            sprintf('quadprog threw an error: %s', ME.message), mFlags);
        return;
    end

    if rawflag <= 0 || isempty(x) || numel(x) ~= d || any(~isfinite(x))
        msg = sprintf('quadprog did not converge to a valid point (rawExitflag=%g).', rawflag);
        if isstruct(output) && isfield(output, 'message') && ~isempty(output.message)
            msg = output.message;
        end
        sol = failSol(d, toc(t0)*1000, -abs(max(1, rawflag)), rawflag, msg, mFlags);
        sol.info.rawOutput = output;
        return;
    end

    x = double(x(:));

    % Recompute full objective J(x) directly and check constant agreement
    J = sum((w.') .* sum((x - U_prop).^2, 1));
    c_const = sum((w.') .* sum(U_prop.^2, 1));
    J_from_fval = fval + c_const;
    objConsistencyErr = abs(J - J_from_fval);

    % Extract original-scale multipliers from quadprog and check 4 KKT conditions
    lam = zeros(size(con.Aineq, 1), 1);
    mu  = zeros(d, 1);
    nu  = zeros(d, 1);
    if isstruct(lambdaQP)
        if isfield(lambdaQP, 'ineqlin') && ~isempty(lambdaQP.ineqlin), lam = double(lambdaQP.ineqlin(:)); end
        if isfield(lambdaQP, 'lower')   && ~isempty(lambdaQP.lower),   mu  = double(lambdaQP.lower(:));   end
        if isfield(lambdaQP, 'upper')   && ~isempty(lambdaQP.upper),   nu  = double(lambdaQP.upper(:));   end
    end

    kktRes = c_kkt_residuals(x, b, con, lam, mu, nu);

    checkTol = max(1e-6, tol);
    if kktRes.primal > checkTol || objConsistencyErr > checkTol || ~isfinite(J)
        sol = failSol(d, toc(t0)*1000, -3, rawflag, ...
            sprintf('quadprog post-check failed (primal=%.3e, objDiff=%.3e).', kktRes.primal, objConsistencyErr), mFlags);
        sol.info.kktResiduals = kktRes;
        sol.info.objConsistencyErr = objConsistencyErr;
        return;
    end

    verifiedKKT = (kktRes.maxResidual <= max(tol, 1e-6));
    if verifiedKKT
        exitflag = 1;
        msg = 'Verified quadprog Pure-QP solution.';
    else
        exitflag = 0;
        msg = sprintf('quadprog primal feasible but KKT maxResidual=%.3e exceeds %.3e.', kktRes.maxResidual, max(tol, 1e-6));
    end

    runtime_ms = toc(t0) * 1000;
    sol = struct( ...
        'action',     x, ...
        'objective',  J, ...
        'runtime_ms', runtime_ms, ...
        'feasible',   true, ...
        'exitflag',   exitflag, ...
        'admission',  [], ...
        'info',       struct( ...
            'method',            'pure_qp_quadprog', ...
            'matlabVersion',     version, ...
            'solverOptions',     usedOpts, ...
            'rawExitflag',       rawflag, ...
            'rawOutput',         output, ...
            'weightedMean',      b, ...
            'constantOffset',    c_const, ...
            'fval',              fval, ...
            'objFromFval',       J_from_fval, ...
            'objConsistencyErr', objConsistencyErr, ...
            'lambda',            lam, ...
            'mu',                mu, ...
            'nu',                nu, ...
            'kktResiduals',      kktRes, ...
            'tol',               tol, ...
            'legacyTolIgnored',  mFlags.legacyTolIgnored, ...
            'rhoIgnored',        mFlags.rhoIgnored, ...
            'message',           msg ...
        ) ...
    );
end

function sol = failSol(d, runtime_ms, exitflag, rawflag, msg, mFlags)
    sol = struct( ...
        'action',     nan(d, 1), ...
        'objective',  NaN, ...
        'runtime_ms', runtime_ms, ...
        'feasible',   false, ...
        'exitflag',   exitflag, ...
        'admission',  [], ...
        'info',       struct( ...
            'method',           'pure_qp_quadprog', ...
            'matlabVersion',    version, ...
            'rawExitflag',      rawflag, ...
            'legacyTolIgnored', mFlags.legacyTolIgnored, ...
            'rhoIgnored',       mFlags.rhoIgnored, ...
            'message',          msg ...
        ) ...
    );
end
