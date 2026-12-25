function sol = simple_rule(name, U_prop, w, u_prev, cfg)
% SIMPLE_RULE  Decision rules found in the O-RAN conflict literature.
%   'energy_first'    the energy xApp always wins ("prioritized ES" in Wadud
%                     et al., arXiv 2411.03326)
%   'hold_default'    always the default action ("set back to default", same
%                     paper); it ignores every proposal
%   'exclude_energy'  weighted mean without the energy xApps, inspired by
%                     deployment-time exclusion. This is NOT PACIFISTA, which
%                     profiles xApps offline and selects them by severity.
%   Each target is projected onto cfg.con with project_blocks. These rules
%   copy a decision idea, not a published system or its results.

    t0 = tic;
    [U_prop, w, ~, con, tol] = b_validate_inputs(U_prop, w, u_prev, cfg);
    K = numel(w);
    role = mod((0:K-1).', 3) + 1;                  % 1 throughput, 2 energy, 3 fairness
    switch name
        case 'energy_first'
            keep = role == 2;
        case 'exclude_energy'
            keep = role ~= 2;
        case 'hold_default'
            keep = [];
        otherwise
            error('comparison:UnknownRule', 'Unknown rule ''%s''.', name);
    end
    if isempty(keep)
        [~, ~, target] = default_config(cfg.M, K, 1);
    else
        target = U_prop(:, keep)*w(keep)/sum(w(keep));
    end
    [x, proj] = project_blocks(target, con, tol);
    ok = proj.converged && proj.feasible;
    sol = struct('action', x, 'objective', sum((x - U_prop).^2, 1)*w, ...
        'runtime_ms', toc(t0)*1000, 'feasible', ok, 'exitflag', 3*ok - 2, ...
        'admission', [], 'info', struct('method', name, 'message', proj.message));
end
