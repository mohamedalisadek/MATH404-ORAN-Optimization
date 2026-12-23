function test_D()
% TEST_D  Standalone Member D tests; no Optimization Toolbox required.
root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root,'radio'));
[cfg,obs,u] = d_reference_case();
k = evaluate_radio(u,obs,cfg);
assert(norm(k.sinrLin-[3;1],inf)<1e-8);
assert(norm(k.capacity_bps-[1e6;3e5],inf)<1e-4);
assert(norm(k.served_bps-[1e6;2e5],inf)<1e-4);
assert(all(k.interference_W==0));
assert(abs(k.allocatedShare-.8)<1e-8 && abs(k.unassignedShare-.2)<1e-8);
assert(abs(k.energy_J-10)<1e-8 && abs(k.bitsPerJ-12000)<1e-6);
assert(abs(k.demandSatisfaction-1)<1e-8 && abs(k.jain-9/13)<1e-8);
assert(abs(k.delivered_bits-120000)<1e-6);
fprintf('[PASS] 1. One-cell hand calculation and idle share.\n');

% Zero demand, zero allocated bandwidth, and undefined ratios.
z = obs; z.demand_bps(:)=0;
kz = evaluate_radio(u,z,cfg);
assert(all(kz.served_bps==0) && isnan(kz.jain) && isnan(kz.demandSatisfaction));
assert(kz.bitsPerJ==0);
ks = evaluate_radio([15;10;0;.3],obs,cfg);
assert(ks.capacity_bps(1)==0 && ks.sinrLin(1)==0 && ks.served_bps(1)==0);
assert(ks.energy_J==10);
cz = cfg; cz.radio.P0_W=0; cz.radio.slope=0;
kez = evaluate_radio(u,obs,cz); assert(isnan(kez.bitsPerJ));
zero = evaluate_radio([0;0;.5;.3],obs,cfg);
assert(zero.demandSatisfaction==0 && isnan(zero.jain));
fprintf('[PASS] 2. Zero demand, zero shares, zero denominators.\n');

% Full/partial/no overlap using hand-computable asymmetric shares.
c3=cfg; c3.M=3;
ob3=struct('demand_bps',1e6*ones(6,1),'gain',zeros(6,3));
ob3.gain(1:2,1)=1e-10; ob3.gain(3:4,2)=1e-10; ob3.gain(5:6,3)=1e-10;
ob3.gain(1:2,2)=1e-11;
u3=[10;10;12;8;5;5;.4;.4;.6;.2;0;0];
k3=evaluate_radio(u3,ob3,c3);
% rx1: overlaps tx3 by .4/.6; rx2: .2/.6 and .2/.2 of tx4.
assert(abs(k3.interference_W(1)-8e-11)<1e-18);
assert(abs(k3.interference_W(2)-1.2e-10)<1e-18);
assert(all(k3.interference_W(3:6)==0));
assert(all(k3.capacity_bps(5:6)==0));
fprintf('[PASS] 3. Cross-cell partial, full and zero overlap.\n');

% Three active cells, same action/gains except increasing cross gains.
c3.T=12; c3.radio.scenario='step'; c3.radio.demandJitter=0;
c3.radio.gainJitter_dB=0; c3.radio.stepIndex=7; c3.radio.stepMultiplier=3;
tr=make_trace(c3,44);
assert(isequal(tr(7).demand_bps,3*tr(6).demand_bps));
u3=[repmat([15;10],3,1);repmat([.5;.3],3,1)];
ob3=tr(1);
ob0=ob3;
for i=1:6
    m=ceil(i/2); ob0.gain(i,setdiff(1:3,m))=0;
end
kn=evaluate_radio(u3,ob0,c3); ki=evaluate_radio(u3,ob3,c3);
assert(all(ki.capacity_bps<=kn.capacity_bps+1e-8));
assert(any(ki.capacity_bps<kn.capacity_bps));
assert(all(ki.served_bps<=ki.capacity_bps & ki.served_bps<=ob3.demand_bps));
assert(all(abs(ki.allocatedShare-.8)<1e-10));
assert(abs(ki.energy_J-30)<1e-8);
fprintf('[PASS] 4. Three active cells, interference monotonicity and demand step.\n');

% Determinism and RNG isolation, including method order.
c3.radio.demandJitter=.1; c3.radio.gainJitter_dB=1;
rngBefore=rng; tr1=make_trace(c3,42); rngAfter=rng;
assert(isequal(rngBefore,rngAfter));
assert(isequal(tr1,make_trace(c3,42)));
assert(~isequal(tr1,make_trace(c3,43)));
first=evaluate_radio(u3,tr1(1),c3);
evaluate_radio([repmat([20;15],3,1);repmat([.6;.4],3,1)],tr1(1),c3);
assert(isequaln(first,evaluate_radio(u3,tr1(1),c3)));
fprintf('[PASS] 5. Seed replay, method-order determinism and RNG isolation.\n');

% Light demand fully served while resources remain idle; congested case.
cl=cfg; cl.T=1; cl.radio.baseDemand_bps=[1e5;1e5]; cl.radio.demandJitter=0;
cl.radio.baseGain=obs.gain; cl.radio.gainJitter_dB=0;
cl.radio.scenario='light'; light=make_trace(cl,1);
kl=evaluate_radio(u,light(1),cl);
assert(kl.demandSatisfaction==1 && kl.allocatedShare<1);
cl.radio.scenario='congestion'; cl.radio.baseDemand_bps=[1e6;1e6];
heavy=make_trace(cl,1); kh=evaluate_radio(u,heavy(1),cl);
assert(kh.demandSatisfaction<1);
fprintf('[PASS] 6. Light load with idle share and congested service.\n');

mustFail(@() evaluate_radio([15;10;.8;.4],obs,cfg),'evaluate_radio:ShareBudget');
mustFail(@() evaluate_radio([15;-10;.5;.3],obs,cfg),'evaluate_radio:InvalidAction');
mustFail(@() evaluate_radio([15;10;-.1;.3],obs,cfg),'evaluate_radio:InvalidAction');
mustFail(@() evaluate_radio(u,struct('demand_bps',[-1;2],'gain',obs.gain),cfg),'');
mustFail(@() evaluate_radio(u,struct('demand_bps',obs.demand_bps,'gain',[1;-1]),cfg),'');
mustFail(@() evaluate_radio(u.',obs,cfg),'');
mustFail(@() evaluate_radio([NaN;10;.5;.3],obs,cfg),'');
mustFail(@() evaluate_radio(u,struct('demand_bps',obs.demand_bps,'gain',[Inf;1]),cfg),'');
fprintf('[PASS] 7. Malformed physical inputs and aggregate budget rejected.\n');
fprintf('ALL 7 D TEST GROUPS PASSED (MATLAB %s).\n',version);
end

function mustFail(f,id)
try
    f();
catch e
    if ~isempty(id), assert(strcmp(e.identifier,id),'Unexpected error: %s',e.identifier); end
    return
end
error('test_D:ExpectedFailure','Invalid input unexpectedly succeeded.');
end

