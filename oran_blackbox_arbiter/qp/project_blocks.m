function [x, info] = project_blocks(b, con, tol)
% PROJECT_BLOCKS  Exact Euclidean projection onto disjoint bounded-simplex blocks.
%   [x, info] = project_blocks(b, con, tol) solves:
%       min_x  0.5 * ||x - b||_2^2
%       s.t.   con.Aineq * x <= con.bineq,   con.lb <= x <= con.ub
%   where rows of con.Aineq form disjoint binary (0/1) blocks covering every
%   coordinate exactly once. Uses clipping and 1D bisection (zero toolbox calls).
%
%   Note on multiplier scale: info.theta (aliased as info.lambda) is the shift
%   for the 0.5*||x - b||^2 projection subproblem, NOT the unscaled 2*theta
%   multiplier of J(x) = sum_k w_k ||x - a_k||_2^2.

    if nargin < 2 || ~isstruct(con)
        error('project_blocks:InvalidInput', 'Expected (b, con[, tol]) inputs.');
    end
    if nargin < 3 || isempty(tol)
        tol = 1e-8;
    else
        if ~isnumeric(tol) || ~isscalar(tol) || ~isreal(tol) || ~isfinite(tol) || tol <= 0
            error('project_blocks:InvalidTolerance', 'tol must be a positive finite real scalar.');
        end
        tol = double(tol);
    end

    if ~isnumeric(b) || ~isvector(b) || size(b, 2) ~= 1 || ~isreal(b) || any(~isfinite(b))
        error('project_blocks:InvalidTarget', 'b must be a finite real column vector (d x 1).');
    end
    b = double(b);
    d = numel(b);

    requiredCon = {'lb', 'ub', 'Aineq', 'bineq'};
    for k = 1:numel(requiredCon)
        if ~isfield(con, requiredCon{k})
            error('project_blocks:MissingConstraintField', 'con is missing required field "%s".', requiredCon{k});
        end
    end

    lb = con.lb;
    ub = con.ub;
    A  = con.Aineq;
    h  = con.bineq;

    if ~isnumeric(lb) || ~isequal(size(lb), [d, 1]) || ~isreal(lb) || any(~isfinite(lb))
        error('project_blocks:InvalidBounds', 'con.lb must be a finite real (d x 1) vector.');
    end
    if ~isnumeric(ub) || ~isequal(size(ub), [d, 1]) || ~isreal(ub) || any(~isfinite(ub))
        error('project_blocks:InvalidBounds', 'con.ub must be a finite real (d x 1) vector.');
    end
    if ~isnumeric(A) || size(A, 2) ~= d || ~isreal(A) || any(~isfinite(A(:))) || isempty(A)
        error('project_blocks:InvalidAineq', 'con.Aineq must be a non-empty finite real (R x d) matrix.');
    end
    R = size(A, 1);
    if ~isnumeric(h) || ~isequal(size(h), [R, 1]) || ~isreal(h) || any(~isfinite(h))
        error('project_blocks:InvalidBineq', 'con.bineq must be a finite real (R x 1) vector.');
    end

    lb = double(lb);
    ub = double(ub);
    A  = double(full(A));
    h  = double(h);

    % Validate strict disjoint binary partition covering every coordinate once
    if any(A(:) ~= 0 & A(:) ~= 1)
        error('project_blocks:NonBinaryAineq', 'con.Aineq must contain only 0 and 1 entries.');
    end
    colSums = sum(A, 1);
    if any(colSums ~= 1)
        error('project_blocks:InvalidPartition', ...
            'Each coordinate must belong to exactly one block row in con.Aineq.');
    end
    rowCounts = sum(A, 2);
    if any(rowCounts < 1)
        error('project_blocks:EmptyBlock', 'Every row of con.Aineq must contain at least one coordinate.');
    end

    maxIter = 80;
    feasTol = 1e-12;
    bisectTol = min(tol * 1e-4, 1e-12);

    x = nan(d, 1);
    theta = nan(R, 1);
    iterations = zeros(R, 1);

    for rIdx = 1:R
        idx = find(A(rIdx, :) == 1);
        b_blk = b(idx);
        l_blk = lb(idx);
        u_blk = ub(idx);
        B     = h(rIdx);

        % Check block feasibility: l <= u and sum(l) <= B
        if any(l_blk > u_blk + feasTol)
            info = failInfo(R, sprintf('Infeasible block %d: lb exceeds ub.', rIdx));
            x = nan(d, 1);
            return;
        end
        % Clamp microscopic roundoff ties l <= u
        l_eff = min(l_blk, u_blk);
        u_eff = max(l_blk, u_blk);

        if sum(l_eff) > B + feasTol
            info = failInfo(R, sprintf('Infeasible block %d: sum(lb)=%.12g exceeds budget %.12g.', rIdx, sum(l_eff), B));
            x = nan(d, 1);
            return;
        end

        % Try theta = 0 first
        z0 = min(u_eff, max(l_eff, b_blk));
        if sum(z0) <= B
            x(idx) = z0;
            theta(rIdx) = 0.0;
            iterations(rIdx) = 0;
        else
            lo = 0.0;
            hi = max(0.0, max(b_blk - l_eff));
            % Guard upper endpoint against 1-ULP overshoot when b - hi == l_eff
            if sum(min(u_eff, max(l_eff, b_blk - hi))) > B
                hi = hi + max(1.0, abs(hi)) * 1e-14;
                if sum(min(u_eff, max(l_eff, b_blk - hi))) > B
                    % Only roundoff beyond B when sum(l_eff) <= B + feasTol
                    z_blk = l_eff;
                    x(idx) = z_blk;
                    theta(rIdx) = hi;
                    iterations(rIdx) = 0;
                    continue;
                end
            end

            itUsed = 0;
            for it = 1:maxIter
                itUsed = it;
                mid = 0.5 * (lo + hi);
                z_mid = min(u_eff, max(l_eff, b_blk - mid));
                if sum(z_mid) > B
                    lo = mid;
                else
                    hi = mid;
                end
                if (hi - lo) <= max(bisectTol, 2 * eps(max(1.0, hi)))
                    break;
                end
            end

            theta(rIdx) = hi;
            x(idx) = min(u_eff, max(l_eff, b_blk - hi));
            iterations(rIdx) = itUsed;
        end
    end

    % Verify global primal feasibility of assembled vector against original bounds
    primalViol = max([0; lb - x; x - ub; A * x - h]);
    checkTol = max(tol, 1e-9);
    isFeas = all(isfinite(x)) && (primalViol <= checkTol);

    if ~isFeas
        x = nan(d, 1);
        info = failInfo(R, sprintf('Projection failed primal feasibility check (max viol = %.3e).', primalViol));
        info.iterations = iterations;
        info.maxPrimalViolation = primalViol;
        return;
    end

    info = struct( ...
        'converged',          true, ...
        'feasible',           true, ...
        'theta',              theta, ...
        'lambda',             theta, ...
        'iterations',         iterations, ...
        'maxIterations',      maxIter, ...
        'bisectTol',          bisectTol, ...
        'maxPrimalViolation', primalViol, ...
        'message',            'Converged (projection-scale theta).' ...
    );
end

function info = failInfo(R, msg)
    info = struct( ...
        'converged',          false, ...
        'feasible',           false, ...
        'theta',              nan(R, 1), ...
        'lambda',             nan(R, 1), ...
        'iterations',         zeros(R, 1), ...
        'maxIterations',      80, ...
        'bisectTol',          NaN, ...
        'maxPrimalViolation', NaN, ...
        'message',            msg ...
    );
end
