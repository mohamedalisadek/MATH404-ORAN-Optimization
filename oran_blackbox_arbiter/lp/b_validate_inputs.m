function [U_prop, w, u_prev, con, tol] = b_validate_inputs(U_prop, w, u_prev, cfg)
% B_VALIDATE_INPUTS  Reject malformed solver inputs with a named lp:* error.
%   Nothing is clipped, transposed or rescaled. Well-formed limits that
%   simply have no feasible point are left for solve_lp to report.

    tol = 1e-8;
    must(isstruct(cfg) && isscalar(cfg), 'InvalidConfig', 'cfg must be a scalar struct.');
    if isfield(cfg, 'tol') && isnumeric(cfg.tol)
        must(isscalar(cfg.tol) && isReal(cfg.tol) && cfg.tol > 0, ...
            'InvalidTolerance', 'cfg.tol must be a positive finite scalar.');
        tol = max(tol, double(cfg.tol));   % 1e-8 absorbs round-off from the last step
    end
    inUnit = @(v) all(v(:) >= -tol & v(:) <= 1 + tol);

    % Proposals, weights and previous action
    must(ismatrix(U_prop) && ~isempty(U_prop) && isReal(U_prop), ...
        'InvalidProposals', 'U_prop must be a nonempty finite real d x K matrix.');
    [d, K] = size(U_prop);
    must(inUnit(U_prop), 'ProposalsOutOfRange', 'U_prop must be normalized to [0,1].');
    must(isequal(size(w), [K 1]) && isReal(w), ...
        'InvalidWeights', 'w must be a finite real %d x 1 vector.', K);
    must(all(w > 0), 'NonPositiveWeights', 'Every weight must be positive.');
    must(abs(sum(w) - 1) <= tol, 'WeightsDoNotSumToOne', 'Weights sum to %.12g, not 1.', sum(w));
    must(isequal(size(u_prev), [d 1]) && isReal(u_prev), ...
        'InvalidPrevAction', 'u_prev must be a finite real %d x 1 vector.', d);
    must(inUnit(u_prev), 'PrevActionOutOfRange', 'u_prev must be normalized to [0,1].');

    % Limits supplied by A
    must(isfield(cfg, 'con') && isstruct(cfg.con) && ...
        all(isfield(cfg.con, {'lb', 'ub', 'Aineq', 'bineq'})), ...
        'MissingConstraints', 'cfg.con needs the fields lb, ub, Aineq and bineq.');
    con = cfg.con;
    must(isequal(size(con.lb), [d 1]) && isequal(size(con.ub), [d 1]) && ...
        isReal(con.lb) && isReal(con.ub), ...
        'InvalidBounds', 'lb and ub must be finite real %d x 1 vectors.', d);
    must(inUnit(con.lb) && inUnit(con.ub), 'BoundsOutOfRange', 'lb and ub must lie in [0,1].');

    % Budget rows: M power rows, then M share rows, each selecting one cell
    M = size(con.Aineq, 1) / 2;
    N = d / (2*M);
    must(M >= 1 && mod(M, 1) == 0 && mod(N, 1) == 0 && isReal(con.Aineq) && ...
        isequal(full(double(con.Aineq)), kron(eye(2*M), ones(1, N))), 'InvalidAineq', ...
        'Aineq must hold M power rows then M share rows, ordered by cell then slice.');
    must(isequal(size(con.bineq), [2*M 1]) && isReal(con.bineq), ...
        'InvalidBineq', 'bineq must be a finite real %d x 1 vector.', 2*M);
    declared = struct('M', M, 'N', N, 'K', K);
    for name = {'M', 'N', 'K'}
        key = name{1};
        must(~isfield(cfg, key) || isequal(double(cfg.(key)), declared.(key)), ...
            'DimensionMismatch', 'cfg.%s disagrees with the input sizes (%g).', key, declared.(key));
    end

    U_prop = double(U_prop);  w = double(w);  u_prev = double(u_prev);
    for name = {'lb', 'ub', 'Aineq', 'bineq'}
        con.(name{1}) = double(con.(name{1}));
    end
end

function ok = isReal(v)
    ok = isnumeric(v) && isreal(v) && all(isfinite(v(:)));
end

function must(ok, id, msg, varargin)
    if ~ok
        error(['lp:' id], msg, varargin{:});
    end
end
