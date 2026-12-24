function [U_fault,rec] = inject_fault(U_clean,fault,t)
% INJECT_FAULT  Corrupt one xApp's proposal column at time step t.
%   [U_fault,rec] = inject_fault(U_clean,fault,t) takes fault.kind ('none',
%   'spike' or 'drift'), fault.xapp, fault.start and fault.rate. A spike sets
%   the column to 1 at t == start. A drift adds rate*(t-start+1) from start
%   on, capped at 1. rec holds xapp, t and the faulted column as value, or
%   NaN in all three when no fault applies. Errors core:InvalidFault on an
%   unknown kind and, for spike and drift at any step, on a bad xApp index or
%   a negative rate.

    U_fault = U_clean;
    rec = struct('xapp',NaN,'t',NaN,'value',NaN);
    if ~any(strcmp(fault.kind,{'none','spike','drift'}))
        error('core:InvalidFault','Unknown fault kind ''%s''.',fault.kind);
    end
    if strcmp(fault.kind,'none')
        return
    end
    k = fault.xapp;
    if ~ismember(k,1:size(U_clean,2))
        error('core:InvalidFault','fault.xapp must be an index from 1 to %d.', ...
            size(U_clean,2));
    end
    if isfield(fault,'rate') && fault.rate < 0
        error('core:InvalidFault','fault.rate must not be negative.');
    end
    if t < fault.start || (strcmp(fault.kind,'spike') && t > fault.start)
        return
    end

    if strcmp(fault.kind,'spike')
        U_fault(:,k) = 1;
    else
        U_fault(:,k) = min(1, U_clean(:,k) + fault.rate*(t - fault.start + 1));
    end
    rec = struct('xapp',k,'t',t,'value',U_fault(:,k));
end
