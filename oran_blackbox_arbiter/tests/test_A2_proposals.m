function test_A2_proposals()
% TEST_A2_PROPOSALS  xApp proposals and fault injection (Task 2).

% Fixture values at two demand levels.
[c,~,u0] = default_config(1,3,1);
o1 = struct('demand_bps',[1e6;5e5]); o3 = struct('demand_bps',[3e6;1.5e6]);
U1 = propose_actions(o1,u0,c); U3 = propose_actions(o3,u0,c);
assert(isequal(size(U1),[4 3]))
assert(norm(U1(:,1)-[.75;2/3;.70;.60],inf)<1e-10)
assert(norm(U3(:,1)-[.875;.80;.85;.76],inf)<1e-10)
assert(norm(U1(:,2)-[.2;1/6;.30;4/15],inf)<1e-10)     % energy
assert(norm(U1(:,3)-[7/15;7/15;.4125;.4125],inf)<1e-10) % fairness, Lbar=5/12
assert(all(max(abs(U3-U1))>.03))               % every xApp reacts to demand

% No fault before the start step; a spike sets one column to 1.
f = struct('kind','spike','xapp',2,'start',5,'rate',0);
[Uf,rec] = inject_fault(U1,f,4);
assert(isequal(Uf,U1))
assertNoFault(rec)
[Uf,rec] = inject_fault(U1,f,5);
assert(all(Uf(:,2)==1) && isequal(Uf(:,[1 3]),U1(:,[1 3])))
assert(rec.xapp==2 && rec.t==5 && isequal(rec.value,ones(4,1)))
[Uf,rec] = inject_fault(U1,f,6);                % a spike lasts one step
assert(isequal(Uf,U1))
assertNoFault(rec)

% Kind 'none' never changes the proposals.
[Uf,rec] = inject_fault(U1,struct('kind','none','xapp',2,'start',5,'rate',.5),5);
assert(isequal(Uf,U1))
assertNoFault(rec)

% Drift grows from the start step and is capped at 1.
f = struct('kind','drift','xapp',2,'start',5,'rate',.01);
assert(isequal(inject_fault(U1,f,4),U1))
assert(norm(inject_fault(U1,f,5)-U1-[zeros(4,1) .01*ones(4,1) zeros(4,1)],inf)<1e-10)
[Uf,rec] = inject_fault(U1,f,9);
assert(norm(Uf(:,2)-U1(:,2)-.05,inf)<1e-10 && isequal(Uf(:,[1 3]),U1(:,[1 3])))
assert(rec.xapp==2 && rec.t==9 && isequal(rec.value,Uf(:,2)))
Uf = inject_fault(U1,f,500);
assert(all(Uf(:,2)==1))

% Invalid faults stop with a named error.
bad = f; bad.kind = 'stuck';
assertError(@() inject_fault(U1,bad,1),'core:InvalidFault')
bad = f; bad.xapp = 4;
assertError(@() inject_fault(U1,bad,5),'core:InvalidFault')

% Fifteen xApps: size, range, and copies of a role offset by .02 each.
[c15,~,u15] = default_config(1,15,1);
U = propose_actions(o1,u15,c15);
assert(isequal(size(U),[4 15]) && all(U(:)>=0 & U(:)<=1))
assert(norm(U(:,4)-U(:,1)-.02,inf)<1e-10 && norm(U(:,14)-U(:,2)-.08,inf)<1e-10)
U = propose_actions(struct('demand_bps',[1e9;1e9]),u15,c15);
assert(all(U(:)<=1) && all(U(:,13)==1))           % offsets are clipped

% Two cells: cell-major order, fairness uses each cell's own mean load.
[c2,~,u2] = default_config(2,3,1);
U = propose_actions(struct('demand_bps',[1e6;5e5;3e6;1.5e6]),u2,c2);
assert(isequal(size(U),[8 3]))
assert(norm(U([1 2 5 6],:)-U1,inf)<1e-10 && norm(U([3 4 7 8],:)-U3,inf)<1e-10)
testPreviousAction();
testRejectedFaults();
disp('test_A2_proposals passed')
end

function testPreviousAction()
[c,~,u0] = default_config(2,5,1);
obs = struct('demand_bps',[1e6;5e5;3e6;1.5e6]);
other = [.2;.9;.7;.1;.3;.6;.25;.75];
assert(~isequal(other,u0))
gap = propose_actions(obs,u0,c) - propose_actions(obs,other,c);
assert(max(abs(gap),[],'all')<1e-12)
end

function testRejectedFaults()
U = .5*ones(4,3);
f = struct('kind','drift','xapp',2,'start',5,'rate',-.01);
for t = [1 5]
    assertError(@() inject_fault(U,f,t),'core:InvalidFault')
end
% A bad xApp is caught at once, not only when the fault starts.
for kind = {'spike','drift'}
    f = struct('kind',kind{1},'xapp',4,'start',5,'rate',0);
    for t = [1 5 9]
        assertError(@() inject_fault(U,f,t),'core:InvalidFault')
    end
end
assert(isequal(inject_fault(U,struct('kind','none','xapp',4,'start',5,'rate',0),5),U))
end

function assertNoFault(rec)
assert(all(isfield(rec,{'xapp','t','value'})))
assert(isnan(rec.xapp) && isnan(rec.t) && isnan(rec.value))
end

function assertError(fn,id)
try
    fn();
catch err
    assert(strcmp(err.identifier,id),'Expected %s, got %s: %s',id,err.identifier,err.message)
    return
end
error('test_A2_proposals:NoError','Expected error %s, none raised.',id)
end
