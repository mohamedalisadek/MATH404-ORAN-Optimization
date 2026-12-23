function run_D_demo()
% RUN_D_DEMO  D-only reproducible comparison of FIXED physical actions.
% These are not solver results, and no ranking of LP vs QP is implied.
root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root,'radio'));
[cfg,obs,ref]=d_reference_case();
fixture=evaluate_radio(ref,obs,cfg);
cfg.M=3; cfg.T=40; cfg.radio.scenario='step';
cfg.radio.stepIndex=21; cfg.radio.stepMultiplier=3;
seed=42; trace=make_trace(cfg,seed);
labels={'low_allocation';'reference_allocation';'high_allocation'};
actions=[repmat([10;10],3,1),repmat([15;10],3,1),repmat([20;15],3,1); ...
    repmat([.35;.25],3,1),repmat([.5;.3],3,1),repmat([.6;.4],3,1)];
data=zeros(cfg.T*numel(labels),7);
actionName=cell(size(data,1),1);
row=0;
for a=1:numel(labels)
    for t=1:cfg.T
        k=evaluate_radio(actions(:,a),trace(t),cfg);
        row=row+1; actionName{row}=labels{a};
        data(row,:)=[t,sum(k.served_bps),k.demandSatisfaction,k.energy_J,k.bitsPerJ,k.jain,mean(k.allocatedShare)];
    end
end
records=array2table(data,'VariableNames',{'step','served_bps','demandSatisfaction','energy_J','bitsPerJ','jain','allocatedMean'});
records=addvars(records,actionName,'Before',1);
out=fullfile(root,'results','D'); if ~exist(out,'dir'), mkdir(out); end
writetable(records,fullfile(out,'fixed_action_trace.csv'));
matlabVersion=version;
save(fullfile(out,'fixed_action_trace.mat'),'cfg','seed','trace','actions','labels','records','fixture','matlabVersion');
fig=figure('Visible','off','Color','w','Position',[100 100 1100 600]);
tiledlayout(2,2,'TileSpacing','compact');
metrics={'served_bps','demandSatisfaction','bitsPerJ','allocatedMean'};
ylabels={'Served throughput (Mbit/s)','Demand satisfaction','Energy efficiency (bits/J)','Allocated fraction'};
for j=1:4
    nexttile; hold on;
    for a=1:numel(labels)
        mask=strcmp(records.actionName,labels{a}); y=records.(metrics{j})(mask);
        if j==1, y=y/1e6; end
        plot(records.step(mask),y,'LineWidth',1.5,'DisplayName',strrep(labels{a},'_',' '));
    end
    xline(cfg.radio.stepIndex,'--','Demand step','HandleVisibility','off'); grid on;
    xlabel('Step'); ylabel(ylabels{j});
    if j==1, legend('Location','best'); end
end
sgtitle('D-only fixed actions on the same three-cell trace');
exportgraphics(fig,fullfile(out,'fixed_action_comparison.png'),'Resolution',150);
close(fig);
fprintf('D demo saved %d measured evaluation rows in %s\n',height(records),out);
end
