function [cfg,U_prop,w,u_prev,obs] = reference_case()
% REFERENCE_CASE  Shared fixture from the guide's "Independent reference case".
% One cell, two slices, three xApps. Radio values are illustrative.
% cfg.con is written out literally so it can check build_constraints.

    cfg = default_config(1,3,1);
    cfg.con = struct('lb',[.12;0;.20;.20],'ub',[1;.88;.90;.80], ...
        'Aineq',[1 1 0 0;0 0 1 1],'bineq',[1.2;1]);
    U_prop = [1 .2 .4; .2 .2 .8; .8 .5 .4; .2 .3 .6];
    w = [.40;.35;.25];
    u_prev = [.60;.40;.55;.45];
    obs = struct('demand_bps',[1e6;2e5],'gain',[1e-10;3e-11]);
end
