function test_A()
% TEST_A  Run every Member A task test that exists, in order.
names = {'test_A1_config','test_A2_proposals','test_A3_solvers', ...
    'test_A4_run_case','test_A5_batch','test_A6_main'};
present = cellfun(@(n) exist(n,'file')==2, names);
for k = find(present)
    feval(names{k});
end
fprintf('test_A ran: %s\n', listNames(names(present)));
fprintf('test_A not present yet: %s\n', listNames(names(~present)));
end

function s = listNames(names)
if isempty(names), s = '(none)'; else, s = strjoin(names,', '); end
end
