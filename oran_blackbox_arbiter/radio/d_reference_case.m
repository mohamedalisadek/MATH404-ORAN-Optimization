function [cfg,obs,u_phys] = d_reference_case()
% D-only reference fixture; intentionally separate from A's reference_case.
cfg = struct('M',1,'N',2,'K',3,'T',1,'dt_s',0.1, ...
    'Pmin_W',5,'Pmax_W',30,'Ptot_W',40,'sMin',[.15;.20], ...
    'dp_W',12,'ds',.35,'rho',.2,'tol',1e-8,'enableMILP',false);
cfg.radio = struct('B_Hz',1e6,'N0_W_Hz',1e-15,'P0_W',50,'slope',2);
obs = struct('demand_bps',[1e6;2e5],'gain',[1e-10;3e-11]);
u_phys = [15;10;.50;.30];
end
