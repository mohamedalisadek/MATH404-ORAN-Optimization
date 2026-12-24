function [cfg,w,u0] = default_config(M,K,T)
% DEFAULT_CONFIG  Shared configuration for M cells, K xApps and T steps.
%   [cfg,w,u0] = default_config(M,K,T) returns two slices per cell and the
%   fixture radio values. There is no rho field (pure QP). w is K x 1 and u0
%   is the normalized initial action: q = M*N powers then q shares,
%   cell-major.
%   xApp k has role mod(k-1,3)+1 (throughput, energy, fairness); copies of a
%   role split its total weight equally. w is normalized when K < 3.

    cfg = struct('M',M,'N',2,'K',K,'T',T,'dt_s',0.1, ...
        'Pmin_W',5,'Pmax_W',30,'Ptot_W',40,'sMin',[.15;.20], ...
        'dp_W',12,'ds',.35,'tol',1e-8,'enableMILP',false);
    cfg.radio = struct('B_Hz',1e6,'N0_W_Hz',1e-15,'P0_W',50,'slope',2);

    roleWeight = [.40;.35;.25];
    role = mod((0:K-1).',3) + 1;
    copies = accumarray(role,1,[3 1]);
    w = roleWeight(role)./copies(role);
    w = w/sum(w);

    u0 = [repmat([.60;.40],M,1); repmat([.55;.45],M,1)];
end
