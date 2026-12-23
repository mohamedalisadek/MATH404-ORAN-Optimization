function [U_prop, w, u_prev, con, tol, metaFlags] = c_validate_inputs(U_prop, w, u_prev, cfg)
% C_VALIDATE_INPUTS  Validate Member C solver inputs under v2 normalized API.
%   Rejects malformed inputs with explicit named errors. Leaves well-formed
%   constraint infeasibility (lb > ub, sum(lb_blk) > B) to the solvers.

    if nargin < 4 || ~isstruct(cfg)
        error('qp:InvalidConfig', 'Expected inputs (U_prop, w, u_prev, cfg).');
    end

    % Parse cfg.tol safely (do not misread legacy tolerance struct as scalar)
    tol = 1e-8;
    legacyTolIgnored = false;
    if isfield(cfg, 'tol') && ~isempty(cfg.tol)
        if isstruct(cfg.tol)
            legacyTolIgnored = true;
            if isfield(cfg.tol, 'kkt') && isnumeric(cfg.tol.kkt) && isscalar(cfg.tol.kkt) ...
                    && isreal(cfg.tol.kkt) && isfinite(cfg.tol.kkt) && cfg.tol.kkt > 0
                tol = double(cfg.tol.kkt);
            end
        elseif isnumeric(cfg.tol) && isscalar(cfg.tol) && isreal(cfg.tol) ...
                && isfinite(cfg.tol) && cfg.tol > 0
            tol = double(cfg.tol);
        else
            error('qp:InvalidTolerance', 'cfg.tol must be a positive finite real scalar.');
        end
    end

    if ~isnumeric(U_prop) || ndims(U_prop) ~= 2 || isempty(U_prop) || ~isreal(U_prop) || any(~isfinite(U_prop(:)))
        error('qp:InvalidProposals', 'U_prop must be a non-empty finite real (d x K) matrix.');
    end
    U_prop = double(U_prop);
    [d, K] = size(U_prop);

    if ~isnumeric(w) || ~isequal(size(w), [K, 1]) || ~isreal(w) || any(~isfinite(w))
        error('qp:InvalidWeights', 'w must be a finite real (%d x 1) column vector.', K);
    end
    w = double(w);
    if any(w <= 0)
        error('qp:NonPositiveWeights', 'All entries of w must be strictly positive.');
    end
    if abs(sum(w) - 1.0) > max(1e-9, tol)
        error('qp:WeightsDoNotSumToOne', 'Weights w must sum to 1 (sum=%.12g).', sum(w));
    end

    if ~isnumeric(u_prev) || ~isequal(size(u_prev), [d, 1]) || ~isreal(u_prev) || any(~isfinite(u_prev))
        error('qp:InvalidPrevAction', 'u_prev must be a finite real (%d x 1) column vector.', d);
    end
    u_prev = double(u_prev);

    % Proposals and previous action must be normalized within [0, 1]
    rangeTol = max(1e-12, tol);
    if any(U_prop(:) < -rangeTol) || any(U_prop(:) > 1.0 + rangeTol)
        error('qp:ProposalsOutOfRange', 'Normalized U_prop coordinates must lie in [0, 1].');
    end
    if any(u_prev < -rangeTol) || any(u_prev > 1.0 + rangeTol)
        error('qp:PrevActionOutOfRange', 'Normalized u_prev coordinates must lie in [0, 1].');
    end

    if ~isfield(cfg, 'con') || ~isstruct(cfg.con)
        error('qp:MissingConstraints', 'cfg.con struct (lb, ub, Aineq, bineq) is required.');
    end
    con = cfg.con;
    for fn = {'lb', 'ub', 'Aineq', 'bineq'}
        key = fn{1};
        if ~isfield(con, key)
            error('qp:MissingConstraintField', 'cfg.con is missing "%s".', key);
        end
    end

    if ~isnumeric(con.lb) || ~isequal(size(con.lb), [d, 1]) || ~isreal(con.lb) || any(~isfinite(con.lb))
        error('qp:InvalidBounds', 'cfg.con.lb must be a finite real (%d x 1) vector.', d);
    end
    if ~isnumeric(con.ub) || ~isequal(size(con.ub), [d, 1]) || ~isreal(con.ub) || any(~isfinite(con.ub))
        error('qp:InvalidBounds', 'cfg.con.ub must be a finite real (%d x 1) vector.', d);
    end
    con.lb = double(con.lb);
    con.ub = double(con.ub);

    if any(con.lb < -rangeTol) || any(con.lb > 1.0 + rangeTol) ...
            || any(con.ub < -rangeTol) || any(con.ub > 1.0 + rangeTol)
        error('qp:BoundsOutOfNormalizedRange', ...
            'Normalized box limits cfg.con.lb and cfg.con.ub must lie within [0, 1].');
    end

    if ~isnumeric(con.Aineq) || size(con.Aineq, 2) ~= d || ~isreal(con.Aineq) || any(~isfinite(con.Aineq(:))) || isempty(con.Aineq)
        error('qp:InvalidAineq', 'cfg.con.Aineq must be a non-empty finite real (2M x %d) matrix.', d);
    end
    A = double(full(con.Aineq));
    R = size(A, 1);
    if ~isnumeric(con.bineq) || ~isequal(size(con.bineq), [R, 1]) || ~isreal(con.bineq) || any(~isfinite(con.bineq))
        error('qp:InvalidBineq', 'cfg.con.bineq must be a finite real (%d x 1) vector.', R);
    end
    con.Aineq = A;
    con.bineq = double(con.bineq);

    % Check disjoint binary partition and cell-major layout (2*M rows: M power + M share)
    if any(A(:) ~= 0 & A(:) ~= 1)
        error('qp:NonBinaryAineq', 'cfg.con.Aineq must contain only 0 and 1.');
    end
    if any(sum(A, 1) ~= 1) || any(sum(A, 2) < 1)
        error('qp:InvalidPartition', 'cfg.con.Aineq rows must partition all %d coordinates cleanly.', d);
    end

    if mod(R, 2) ~= 0 || mod(d, 2) ~= 0
        error('qp:InvalidLayout', 'Expected even R=2*M budget rows and even d=2*M*N coordinates.');
    end
    M_inferred = R / 2;
    q_inferred = d / 2;
    if mod(q_inferred, M_inferred) ~= 0
        error('qp:InvalidLayout', 'Action dimension d/2 must be divisible by M = size(Aineq,1)/2.');
    end
    N_inferred = q_inferred / M_inferred;

    % Validate optional cfg.M, cfg.N, cfg.K if supplied
    if isfield(cfg, 'M') && ~isempty(cfg.M)
        validateDim(cfg.M, 'cfg.M', M_inferred);
    end
    if isfield(cfg, 'N') && ~isempty(cfg.N)
        validateDim(cfg.N, 'cfg.N', N_inferred);
    end
    if isfield(cfg, 'K') && ~isempty(cfg.K)
        validateDim(cfg.K, 'cfg.K', K);
    end

    % Verify exact cell-major power rows (1..M) followed by share rows (M+1..2M)
    for m = 1:M_inferred
        ip = (m - 1) * N_inferred + (1:N_inferred);
        is = q_inferred + ip;
        expectedP = zeros(1, d); expectedP(ip) = 1;
        expectedS = zeros(1, d); expectedS(is) = 1;
        if ~isequal(A(m, :), expectedP) || ~isequal(A(M_inferred + m, :), expectedS)
            error('qp:InvalidCellMajorLayout', ...
                'cfg.con.Aineq must follow cell-major ordering: first M power rows, then M share rows.');
        end
    end

    % Compatibility metadata flags (rho is excluded in Pure QP)
    rhoIgnored = [];
    if isfield(cfg, 'rho') && ~isempty(cfg.rho) && isnumeric(cfg.rho) && isscalar(cfg.rho) && cfg.rho ~= 0
        rhoIgnored = double(cfg.rho);
    end

    metaFlags = struct( ...
        'M', M_inferred, 'N', N_inferred, 'K', K, 'd', d, ...
        'legacyTolIgnored', legacyTolIgnored, ...
        'rhoIgnored', rhoIgnored);
end

function validateDim(val, label, expected)
    if ~isnumeric(val) || ~isscalar(val) || ~isreal(val) || ~isfinite(val) || val <= 0 || mod(val, 1) ~= 0
        error('qp:InvalidDimension', '%s must be a positive integer.', label);
    end
    if double(val) ~= expected
        error('qp:DimensionMismatch', '%s=%d disagrees with inferred size %d.', label, double(val), expected);
    end
end
