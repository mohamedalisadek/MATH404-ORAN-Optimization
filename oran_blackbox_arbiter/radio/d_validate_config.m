function [M,N,q,radio,tol] = d_validate_config(cfg)
% D_VALIDATE_CONFIG  Shared validation for D's standalone v2 interface.
validateattributes(cfg.M,{'numeric'},{'scalar','real','finite','integer','positive'});
validateattributes(cfg.N,{'numeric'},{'scalar','real','finite','integer','positive'});
M = double(cfg.M); N = double(cfg.N); q = M*N;
validateattributes(cfg.dt_s,{'numeric'},{'scalar','real','finite','positive'});
radio = cfg.radio;
validateattributes(radio.B_Hz,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(radio.N0_W_Hz,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(radio.P0_W,{'numeric'},{'scalar','real','finite','nonnegative'});
validateattributes(radio.slope,{'numeric'},{'scalar','real','finite','nonnegative'});
tol = 1e-8;
if isfield(cfg,'tol') && isnumeric(cfg.tol)
    validateattributes(cfg.tol,{'numeric'},{'scalar','real','finite','nonnegative','<=',1e-4});
    tol = cfg.tol;
end
end
