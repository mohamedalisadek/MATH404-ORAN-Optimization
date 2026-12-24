function [ok,maxViolation] = check_action(x,con,tol)
% CHECK_ACTION  Solver-independent feasibility check of a normalized action.
%   [ok,maxViolation] = check_action(x,con,tol) returns the largest violation
%   of con.lb <= x <= con.ub and con.Aineq*x <= con.bineq (0 when none), and
%   ok = maxViolation <= tol. maxViolation is Inf when x is not a finite real
%   column vector of the same size as con.lb.

    if ~isnumeric(x) || ~isreal(x) || ~isequal(size(x),size(con.lb)) || any(~isfinite(x))
        maxViolation = Inf;
    else
        maxViolation = max([0; con.lb-x; x-con.ub; con.Aineq*x-con.bineq]);
    end
    ok = maxViolation <= tol;
end
