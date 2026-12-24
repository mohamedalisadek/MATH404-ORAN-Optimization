function con = build_constraints(u_prev,cfg)
% BUILD_CONSTRAINTS  Bounds and cell budgets around the previous action.
%   con = build_constraints(u_prev,cfg) returns lb, ub (d x 1), Aineq
%   (2M x d) and bineq (2M x 1) in normalized units. The first M rows limit
%   each cell's power, the next M its shares. Errors core:InfeasibleConfig
%   (limits that are not finite or cannot be satisfied) or
%   core:InfeasibleAction (u_prev breaks them).

    M = cfg.M; N = cfg.N; q = M*N; tol = cfg.tol;
    limits = [cfg.Pmin_W; cfg.Pmax_W; cfg.Ptot_W; cfg.dp_W; cfg.ds; cfg.sMin(:)];
    if any(~isfinite(limits))
        error('core:InfeasibleConfig','Limits and share floors must be finite.');
    end
    span = cfg.Pmax_W - cfg.Pmin_W;
    if span <= 0 || cfg.dp_W < 0 || cfg.ds < 0 || numel(cfg.sMin) ~= N
        error('core:InfeasibleConfig', ...
            'Need Pmax_W > Pmin_W, dp_W >= 0, ds >= 0 and one share floor per slice.');
    end
    if N*cfg.Pmin_W > cfg.Ptot_W
        error('core:InfeasibleConfig','Minimum powers %g W exceed the cell budget %g W.', ...
            N*cfg.Pmin_W,cfg.Ptot_W);
    end
    if any(cfg.sMin < 0) || sum(cfg.sMin) > 1 + tol
        error('core:InfeasibleConfig','Share floors must be nonnegative and sum to at most 1.');
    end

    powerCap = (cfg.Ptot_W - N*cfg.Pmin_W)/span;
    floorAll = [zeros(q,1); repmat(cfg.sMin(:),M,1)];
    con.Aineq = blkdiag(kron(eye(M),ones(1,N)), kron(eye(M),ones(1,N)));
    con.bineq = [repmat(powerCap,M,1); ones(M,1)];

    if ~isnumeric(u_prev) || ~isreal(u_prev) || ~isequal(size(u_prev),[2*q,1]) ...
            || any(~isfinite(u_prev))
        error('core:InfeasibleAction','u_prev must be a finite real %d x 1 vector.',2*q);
    end
    if any(u_prev < floorAll - tol) || any(u_prev > 1 + tol) ...
            || any(con.Aineq*u_prev > con.bineq + tol)
        error('core:InfeasibleAction', ...
            'u_prev violates the [0,1] range, a share floor or a cell budget.');
    end

    step = [repmat(cfg.dp_W/span,q,1); repmat(cfg.ds,q,1)];
    con.lb = max(floorAll, u_prev - step);
    con.ub = min(1, u_prev + step);
end
