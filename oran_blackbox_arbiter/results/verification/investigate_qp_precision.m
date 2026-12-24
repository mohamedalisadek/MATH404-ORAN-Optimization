function investigate_qp_precision()
% Diagnose the two M=3, K=15, congestion clean QP-KKT exceptions (seeds 2 and 3)
% without modifying any production code. Captures inputs, residuals, raw solver
% outputs, closed-loop vs local replay, and tests minimal solve_qp options.
    root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(fullfile(root,'core'), fullfile(root,'lp'), fullfile(root,'qp'), fullfile(root,'radio'));

    none = struct('kind','none','xapp',2,'start',500,'rate',0);

    for seed = [2 3]
        [cfg, w, u0] = default_config(3, 15, 1000);
        cfg.radio.scenario = 'congestion';
        trace = make_trace(cfg, seed);

        res_kkt = run_case(cfg, 'kkt', trace, w, u0, none, struct());
        res_qp  = run_case(cfg, 'qp',  trace, w, u0, none, struct());

        % 1. Compare closed-loop trajectories vs one-step replay from kkt's history
        [cl_gap, cl_step] = max(max(abs(res_qp.X - res_kkt.X), [], 1));

        before = [u0, res_kkt.X(:, 1:end-1)];
        local_worst = 0; local_step = 0;
        for t = 1:cfg.T
            cfg.con = build_constraints(before(:, t), cfg);
            U = propose_actions(trace(t), before(:, t), cfg);
            q = solve_qp(U, w, before(:, t), cfg);
            k = solve_kkt(U, w, before(:, t), cfg);
            g = max(abs(q.action - k.action));
            if g > local_worst
                local_worst = g;
                local_step = t;
                snap = struct('t', t, 'U', U, 'w', w, 'u_prev', before(:, t), 'con', cfg.con, 'q', q, 'k', k);
            end
        end

        % Also inspect the closed-loop step where res_qp - res_kkt is largest
        cl_prev_qp  = u0; if cl_step > 1, cl_prev_qp  = res_qp.X(:, cl_step-1); end
        cl_prev_kkt = u0; if cl_step > 1, cl_prev_kkt = res_kkt.X(:, cl_step-1); end

        fprintf('\n================ SEED %d (M=3, K=15, congestion clean) ================\n', seed);
        fprintf('Closed-loop max|X_qp - X_kkt| = %.6e at step t=%d (max|prev_qp - prev_kkt|=%.3e)\n', ...
            cl_gap, cl_step, max(abs(cl_prev_qp - cl_prev_kkt)));
        fprintf('One-step replay from KKT history max|q - k| = %.6e at step t=%d\n', ...
            local_worst, local_step);
        fprintf('At local worst t=%d:\n', snap.t);
        fprintf('  solve_qp : J=%.15g, exit=%d, rawflag=%d, alg=%s, iters=%d, firstorder=%.3e, constrviol=%.3e\n', ...
            snap.q.objective, snap.q.exitflag, snap.q.info.rawExitflag, ...
            snap.q.info.rawOutput.algorithm, snap.q.info.rawOutput.iterations, ...
            snap.q.info.rawOutput.firstorderopt, snap.q.info.rawOutput.constrviolation);
        fprintf('  solve_qp  kktResiduals: primal=%.3e, dual=%.3e, stat=%.3e, comp=%.3e\n', ...
            snap.q.info.kktResiduals.primal, snap.q.info.kktResiduals.dual, ...
            snap.q.info.kktResiduals.stationarity, snap.q.info.kktResiduals.complementarity);
        fprintf('  solve_kkt: J=%.15g, theta=[%s], iters=[%s]\n', ...
            snap.k.objective, num2str(snap.k.info.theta.', ' %.4g'), num2str(snap.k.info.projection.iterations.', ' %d'));
        fprintf('  solve_kkt kktResiduals: primal=%.3e, dual=%.3e, stat=%.3e, comp=%.3e\n', ...
            snap.k.info.kktResiduals.primal, snap.k.info.kktResiduals.dual, ...
            snap.k.info.kktResiduals.stationarity, snap.k.info.kktResiduals.complementarity);

        % Print active/near-active constraints at snap.k.action
        bvec = snap.U * snap.w;
        slacks_lb = snap.k.action - snap.con.lb;
        slacks_ub = snap.con.ub - snap.k.action;
        slacks_A  = snap.con.bineq - snap.con.Aineq * snap.k.action;
        fprintf('  Min slacks at KKT opt: lb=%.3e, ub=%.3e, Aineq=%.3e\n', ...
            min(slacks_lb), min(slacks_ub), min(slacks_A));

        % Test candidate quadprog configurations on exact snap inputs
        d = numel(bvec);
        f = -2.0 * bvec;
        H_dense  = 2.0 * eye(d);
        H_sparse = 2.0 * speye(d);

        configs = {
            'sparse_tol1e-12 (current)', H_sparse, optimoptions('quadprog','Display','off','OptimalityTolerance',1e-12,'ConstraintTolerance',1e-12,'StepTolerance',1e-12), [];
            'dense_tol1e-12',            H_dense,  optimoptions('quadprog','Display','off','OptimalityTolerance',1e-12,'ConstraintTolerance',1e-12,'StepTolerance',1e-12), [];
            'sparse_tol1e-14',           H_sparse, optimoptions('quadprog','Display','off','OptimalityTolerance',1e-14,'ConstraintTolerance',1e-12,'StepTolerance',1e-14), [];
            'dense_tol1e-14',            H_dense,  optimoptions('quadprog','Display','off','OptimalityTolerance',1e-14,'ConstraintTolerance',1e-12,'StepTolerance',1e-14), [];
            'dense_tol1e-14_c1e-14',     H_dense,  optimoptions('quadprog','Display','off','OptimalityTolerance',1e-14,'ConstraintTolerance',1e-14,'StepTolerance',1e-14), [];
            'active_set_x0_prev',        H_dense,  optimoptions('quadprog','Algorithm','active-set','Display','off','OptimalityTolerance',1e-12,'ConstraintTolerance',1e-12,'StepTolerance',1e-12), snap.u_prev;
        };

        for idx = 1:size(configs, 1)
            cname = configs{idx, 1}; Hc = configs{idx, 2}; optc = configs{idx, 3}; x0 = configs{idx, 4};
            tic;
            [xz, fval, rf, outp, lamQP] = quadprog(Hc, f, snap.con.Aineq, snap.con.bineq, [], [], snap.con.lb, snap.con.ub, x0, optc);
            ms = toc * 1000;
            Jz = sum((snap.w.') .* sum((xz - snap.U).^2, 1));
            rz = c_kkt_residuals(xz, bvec, snap.con, lamQP.ineqlin, lamQP.lower, lamQP.upper);
            fprintf('  [%-25s] flag=%d it=%2d ms=%.3f |x-kkt|=%.3e |J-Jkkt|=%.3e stat=%.3e comp=%.3e\n', ...
                cname, rf, outp.iterations, ms, max(abs(xz - snap.k.action)), abs(Jz - snap.k.objective), ...
                rz.stationarity, rz.complementarity);
        end
    end
end
