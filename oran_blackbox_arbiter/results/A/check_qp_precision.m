function check_qp_precision()
% CHECK_QP_PRECISION  Which solver is off where QP and KKT differ most?
%   Run from oran_blackbox_arbiter. Replays the two timing cases above 1e-6
%   (M=3, K=15, seeds 2 and 3) on identical inputs. At each case's worst step
%   it compares both solvers with quadprog at tolerances of 1e-14, once with a
%   dense and once with a sparse Hessian (solve_qp uses a sparse one).
    oldPath = path;
    restore = onCleanup(@() path(oldPath));
    addpath('core','lp','qp','radio')
    tight = optimoptions('quadprog','Display','off','OptimalityTolerance',1e-14, ...
        'StepTolerance',1e-14,'ConstraintTolerance',1e-12);
    none = struct('kind','none','xapp',2,'start',500,'rate',0);
    for seed = [2 3]
        [cfg,w,u0] = default_config(3,15,1000);
        cfg.radio.scenario = 'congestion';
        trace = make_trace(cfg,seed);
        res = run_case(cfg,'kkt',trace,w,u0,none,struct());
        before = [u0, res.X(:,1:end-1)];
        worst = 0;
        maxCostGap = 0;
        for t = 1:cfg.T
            cfg.con = build_constraints(before(:,t),cfg);
            U = propose_actions(trace(t),before(:,t),cfg);
            q = solve_qp(U,w,before(:,t),cfg);
            k = solve_kkt(U,w,before(:,t),cfg);
            maxCostGap = max(maxCostGap,abs(q.objective - k.objective));
            gap = max(abs(q.action - k.action));
            if gap > worst
                worst = gap;
                at = struct('t',t,'q',q.action,'k',k.action,'f',-2*U*w,'con',cfg.con);
            end
        end
        fprintf('seed %d: largest gap %.3g at step %d; largest cost gap %.2g\n', ...
            seed,worst,at.t,maxCostGap);
        H = 2*eye(numel(at.f));
        kinds = {'dense',H; 'sparse',sparse(H)};
        for i = 1:2
            z = quadprog(kinds{i,2},at.f,at.con.Aineq,at.con.bineq,[],[], ...
                at.con.lb,at.con.ub,[],tight);
            fprintf('  against tight quadprog, %s Hessian: kkt %.2g, solve_qp %.2g\n', ...
                kinds{i,1},max(abs(at.k - z)),max(abs(at.q - z)));
        end
    end
end
