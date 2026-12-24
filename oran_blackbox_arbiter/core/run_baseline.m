function sol = run_baseline(name,U_prop,w,u_prev,cfg)
% RUN_BASELINE  Projected priority or average baseline.
%   sol = run_baseline(name,U_prop,w,u_prev,cfg) with name 'priority' takes
%   the first highest-weight proposal; 'average' takes the unweighted mean of
%   the proposals. Either is then projected onto cfg.con by project_blocks.
%   sol has the shared solver fields. sol.objective is the weighted squared
%   disagreement sum_k w_k*||x-a_k||^2 of the projected action, for
%   comparison only: the baselines do not optimize it. A failed projection
%   gives a NaN action and objective, feasible false and its message.
%   Errors core:UnknownBaseline for any other name; invalid inputs raise the
%   same qp:* errors as the QP solvers.

    t0 = tic;
    if ~any(strcmp(name,{'priority','average'}))
        error('core:UnknownBaseline','Baseline must be ''priority'' or ''average''.');
    end
    [U_prop,w,~,con,tol] = c_validate_inputs(U_prop,w,u_prev,cfg);

    if strcmp(name,'priority')
        [~,first] = max(w);
        target = U_prop(:,first);
    else
        target = mean(U_prop,2);
    end
    [x,proj] = project_blocks(target,con,tol);

    feasible = proj.converged && proj.feasible && all(isfinite(x));
    if feasible
        objective = sum(w.'.*sum((x-U_prop).^2,1));
        exitflag = 1;
    else
        x = nan(size(target));
        objective = NaN;
        exitflag = -2;
    end
    info = struct('method',['projected_' name],'message',proj.message,'projection',proj);

    sol = struct('action',x,'objective',objective,'runtime_ms',toc(t0)*1000, ...
        'feasible',feasible,'exitflag',exitflag,'admission',[],'info',info);
end
