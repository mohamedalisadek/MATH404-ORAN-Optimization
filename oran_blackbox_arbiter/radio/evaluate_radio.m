function kpi = evaluate_radio(u_phys,obs,cfg)
% EVALUATE_RADIO  Deterministic one-step radio evaluation (no solver or RNG).
% u_phys = [powers in W; fractional shares], both ordered cell then slice.
% obs.gain(i,m) is LINEAR power gain from cell m to representative receiver i.
% Each cell packs its slices contiguously from frequency fraction 0.
[M,N,q,r,tol] = d_validate_config(cfg);
validateattributes(u_phys,{'numeric'},{'real','finite','size',[2*q,1]});
validateattributes(obs.demand_bps,{'numeric'},{'real','finite','nonnegative','size',[q,1]});
validateattributes(obs.gain,{'numeric'},{'real','finite','nonnegative','size',[q,M]});
p = double(u_phys(1:q)); s = double(u_phys(q+1:end));
if any(p<0) || any(s<0) || any(s>1+tol)
    error('evaluate_radio:InvalidAction','Power must be nonnegative; shares in [0,1].');
end
cellOf = ceil((1:q)'/N);
allocated = sum(reshape(s,N,M),1)';
if any(allocated>1+tol)
    error('evaluate_radio:ShareBudget','Cell shares exceed one beyond tolerance.');
end
% A checks static/slew constraints; D does not project or modify decisions.
start = zeros(q,1); stop = zeros(q,1);
for m = 1:M
    idx = (m-1)*N+(1:N);
    stop(idx) = cumsum(s(idx));
    start(idx) = [0; stop(idx(1:end-1))];
end
bandwidth = r.B_Hz*s;
noise = r.N0_W_Hz*bandwidth;
signal = zeros(q,1); interference = zeros(q,1);
sinr = zeros(q,1); capacity = zeros(q,1);
for i = 1:q
    if s(i)==0, continue; end
    signal(i) = p(i)*obs.gain(i,cellOf(i));
    for j = 1:q
        if cellOf(j)==cellOf(i) || s(j)==0, continue; end
        overlap = max(0,min(stop(i),stop(j))-max(start(i),start(j)));
        interference(i) = interference(i)+p(j)*obs.gain(i,cellOf(j))*(overlap/s(j));
    end
    sinr(i) = signal(i)/(noise(i)+interference(i));
    capacity(i) = bandwidth(i)*log1p(sinr(i))/log(2);
end
served = min(capacity,obs.demand_bps);
% All M configured cells are active in the course model; no sleep states.
% Charge commanded power even on a zero-share edge case, but no RF signal
% or interference is attributed to an allocation with no bandwidth.
stationPower = r.P0_W+r.slope*sum(reshape(p,N,M),1)';
energy = sum(stationPower)*cfg.dt_s;
bits = sum(served)*cfg.dt_s;
positive = obs.demand_bps>0;
servedPositive = served(positive);
kpi = struct('sinrLin',sinr,'capacity_bps',capacity,'served_bps',served, ...
    'allocatedShare',allocated,'energy_J',energy,'bitsPerJ',safeRatio(bits,energy), ...
    'demandSatisfaction',safeRatio(sum(served),sum(obs.demand_bps)), ...
    'jain',safeRatio(sum(servedPositive)^2,nnz(positive)*sum(servedPositive.^2)));
% Additional diagnostic fields, not required by A's v2 contract.
kpi.bandwidth_Hz = bandwidth;
kpi.noise_W = noise;
kpi.signal_W = signal;
kpi.interference_W = interference;
kpi.stationPower_W = stationPower;
kpi.delivered_bits = bits;
kpi.unassignedShare = 1-allocated;
end

function v = safeRatio(a,b)
if b==0, v=NaN; else, v=a/b; end
end
