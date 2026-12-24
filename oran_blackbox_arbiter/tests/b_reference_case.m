function [cfg, U_prop, w, u_prev] = b_reference_case()
% B_REFERENCE_CASE  Shared one-cell fixture, copied so B can test without A.
%   Switch to A's reference_case once it exists.

    cfg = struct('M', 1, 'N', 2, 'K', 3, 'tol', 1e-8);
    cfg.con = struct('lb', [.12; 0; .20; .20], 'ub', [1; .88; .90; .80], ...
        'Aineq', [1 1 0 0; 0 0 1 1], 'bineq', [1.2; 1]);
    U_prop = [1 .2 .4; .2 .2 .8; .8 .5 .4; .2 .3 .6];
    w = [.40; .35; .25];
    u_prev = [.60; .40; .55; .45];
end
