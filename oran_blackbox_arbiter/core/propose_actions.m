function U_prop = propose_actions(obs,u_prev,cfg)
% PROPOSE_ACTIONS  Normalized action proposals of the K xApps.
%   U_prop = propose_actions(obs,u_prev,cfg) returns a d x K matrix in [0,1],
%   powers then shares, cell-major. obs.demand_bps is q x 1 (q = M*N).
%   xApp k has role mod(k-1,3)+1 (throughput, energy, fairness); copy r
%   (0, 1, ...) of a role adds .02*r to its target before clipping.

    eta = 1;    % full step to target: no smoothing hidden inside the xApps
    N = cfg.N;
    L = obs.demand_bps./(obs.demand_bps + cfg.radio.B_Hz);
    Lbar = repelem(mean(reshape(L,N,cfg.M),1).',N,1); % cell mean, per slice

    U_prop = zeros(numel(u_prev),cfg.K);
    for k = 1:cfg.K
        switch mod(k-1,3)+1
            case 1      % throughput
                target = [.5+.5*L; .4+.6*L];
            case 2      % energy
                target = [.1+.2*L; .2+.2*L];
            case 3      % fairness
                target = [.3+.4*Lbar; (.7+.3*Lbar)/N];
        end
        r = floor((k-1)/3);
        target = min(1,max(0,target + .02*r));
        U_prop(:,k) = u_prev + eta*(target - u_prev);
    end
end
