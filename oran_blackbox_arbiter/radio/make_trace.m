function trace = make_trace(cfg,seed)
% MAKE_TRACE  Reproducible external trace, independent of method/action.
% Optional cfg.radio fields: scenario ('light','congestion','step'),
% baseDemand_bps (q x 1), baseGain (q x M), demandJitter (fraction in [0,1]),
% gainJitter_dB (nonnegative), stepIndex, stepMultiplier.
% Defaults are illustrative, not measured or standardized channel data.
[M,N,q,r,~] = d_validate_config(cfg);
validateattributes(cfg.T,{'numeric'},{'scalar','real','finite','integer','positive'});
validateattributes(seed,{'numeric'},{'scalar','real','finite','integer','>=',0,'<=',2^32-1});
T = cfg.T;
scenario = validatestring(option(r,'scenario','light'),{'light','congestion','step'});
cellOf = ceil((1:q)'/N);
% Rates scale with bandwidth; default per-slice offered spectral loads.
baseDemand = r.B_Hz*repmat((1./(1:N)).',M,1);
baseGain = zeros(q,M);
for i = 1:q
    slice = mod(i-1,N)+1;
    serving = 1e-10/(slice^1.5);
    for m = 1:M
        baseGain(i,m) = serving/(1+4*abs(m-cellOf(i)))^2;
    end
end
baseDemand = option(r,'baseDemand_bps',baseDemand);
baseGain = option(r,'baseGain',baseGain);
dj = option(r,'demandJitter',0.10);
gj = option(r,'gainJitter_dB',1);
stepIndex = option(r,'stepIndex',floor(T/2)+1);
stepMultiplier = option(r,'stepMultiplier',3);
validateattributes(baseDemand,{'numeric'},{'real','finite','nonnegative','size',[q,1]});
validateattributes(baseGain,{'numeric'},{'real','finite','nonnegative','size',[q,M]});
validateattributes(dj,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
validateattributes(gj,{'numeric'},{'scalar','real','finite','nonnegative'});
validateattributes(stepIndex,{'numeric'},{'scalar','real','finite','integer','>=',1,'<=',T});
validateattributes(stepMultiplier,{'numeric'},{'scalar','real','finite','nonnegative'});
% Use a local stream to avoid disturbing caller's RNG or solver order.
stream = RandStream('mt19937ar','Seed',double(seed));
trace = repmat(struct('demand_bps',zeros(q,1),'gain',zeros(q,M)),T,1);
for t=1:T
    scale=1;
    if strcmp(scenario,'light')
        scale=0.25;
    elseif strcmp(scenario,'congestion')
        scale=3;
    elseif t>=stepIndex
        scale=stepMultiplier;
    end
    trace(t).demand_bps = scale*baseDemand.*(1+dj*(2*rand(stream,q,1)-1));
    % Perturb power gain in dB, then convert to a LINEAR power ratio.
    trace(t).gain = baseGain.*10.^((gj*(2*rand(stream,q,M)-1))/10);
    if any(~isfinite(trace(t).demand_bps)) || any(~isfinite(trace(t).gain(:)))
        error('make_trace:NonfiniteTrace','Trace settings produce nonfinite values.');
    end
end
end

function value = option(r,key,default)
if isfield(r,key), value=r.(key); else, value=default; end
end
