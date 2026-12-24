function u_phys = to_physical(x,cfg)
% TO_PHYSICAL  Normalized action to watts and share fractions.
%   u_phys = to_physical(x,cfg) maps the first q = M*N entries (powers) to
%   Pmin_W + (Pmax_W - Pmin_W)*x and leaves the q shares unchanged.
%   Apply once, just before evaluate_radio.

    q = cfg.M*cfg.N;
    u_phys = x;
    u_phys(1:q) = cfg.Pmin_W + (cfg.Pmax_W - cfg.Pmin_W)*x(1:q);
end
