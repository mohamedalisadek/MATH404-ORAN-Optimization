function out = plot_A(folder)
% PLOT_A  Redraw Member A's figures from the saved summary.csv files.
%   out = plot_A(folder) reads every summary.csv below folder that run_batch
%   wrote and saves PNGs in folder:
%     runtime.png     median, p95 and p99 solver time by problem size, from
%                     the 'scaling' folders when there are any, otherwise
%                     from whatever sizes exist (marked as indicative);
%     comparison.png  the methods against each other, from the other folders
%                     than 'scaling' and 'weights';
%     weights.png     deviation against faulty weight, from 'weights'.
%   A figure without data is not drawn. Points are means over seeds (of the
%   per-seed mean over scenarios), whiskers the smallest and largest seed.
%   out.files lists the PNGs, out.timingSource is 'scaling' or 'other'.
%   Error plot_A:NoData when there is no batch summary.csv.

    [data,group] = readSummaries(folder);
    files = cell(0,1);

    timingSource = 'scaling';
    timing = data(group == "scaling",:);
    if isempty(timing)
        timingSource = 'other';
        timing = data(group == "base",:);
        if isempty(timing)
            timing = data;
        end
    end
    files{end+1,1} = runtimeFigure(timing,timingSource,folder);

    base = data(group == "base",:);
    if ~isempty(base)
        files{end+1,1} = comparisonFigure(base,folder);
    end
    weights = data(group == "weights" & data.scenario == "spike",:);
    if ~isempty(weights)
        files{end+1,1} = weightsFigure(weights,folder);
    end
    out = struct('files',{files},'timingSource',timingSource);
end

function [data,group] = readSummaries(folder)
% All batch summaries below folder; group is 'base', 'scaling' or 'weights',
% taken from the folder names.
    found = dir(fullfile(folder,'**','summary.csv'));
    needed = {'M','K','faultyWeight','seed','scenario','method','meanDeviation', ...
        'peakDeviation','TV','medianMs','p95Ms','p99Ms','bitsPerJ', ...
        'responseSteps','servedMean_bps'};
    tables = cell(numel(found),1);
    groups = cell(numel(found),1);
    for i = 1:numel(found)
        t = readtable(fullfile(found(i).folder,found(i).name), ...
            'TextType','string','Delimiter',',');
        if ~all(ismember(needed,t.Properties.VariableNames))
            continue    % not a batch summary, e.g. single/summary.csv
        end
        here = dir(folder);     % here(1).folder is folder as an absolute path
        [~,top] = fileparts(here(1).folder);
        below = extractAfter(string(found(i).folder),strlength(here(1).folder));
        parts = [string(top); split(below,filesep)];
        kind = "base";
        for name = ["scaling","weights"]
            if any(parts == name)
                kind = name;
            end
        end
        tables{i} = t(:,needed);
        groups{i} = repmat(kind,height(t),1);
    end
    data = vertcat(tables{:});
    group = vertcat(groups{:});
    if isempty(data)
        error('plot_A:NoData','No batch summary.csv below %s.',char(folder));
    end
end

function s = methodStyles()
% Fixed look of each method: colour plus marker and line style, so that the
% methods stay apart without colour. qp and kkt solve one objective.
    s = struct( ...
        'key',{'priority','average','lp','qp','kkt'}, ...
        'label',{'Priority (baseline)','Average (baseline)','LP (L1 objective)', ...
            'QP objective: quadprog','QP objective: KKT (same)'}, ...
        'color',{'#f2a600','#00b894','#257de0','#ec4647','#4a3aa7'}, ...
        'marker',{'^','v','s','o','d'}, ...
        'line',{':','-.','--','-','--'}, ...
        'offset',{-2,-1,0,1,2});    % dodge, so equal values stay visible
end

function [mid,low,high] = overSeeds(t,metric)
% Mean, smallest and largest over seeds of the per-seed mean over the rows.
    seeds = unique(t.seed);
    v = nan(numel(seeds),1);
    for i = 1:numel(seeds)
        v(i) = mean(t.(metric)(t.seed == seeds(i)),'omitnan');
    end
    mid = mean(v,'omitnan');
    low = min(v,[],'omitnan');
    high = max(v,[],'omitnan');
end

function h = drawSeries(ax,x,mid,low,high,style,line)
    h = errorbar(ax,x,mid,mid-low,high-mid,'Color',style.color, ...
        'Marker',style.marker,'MarkerSize',8,'MarkerFaceColor',style.color, ...
        'LineStyle',line,'LineWidth',1.5,'CapSize',4,'DisplayName',style.label);
end

function [fig,layout] = newFigure(rows,columns,width,height,heading,subheading)
    fig = figure('Visible','off','Color','w','Units','pixels', ...
        'Position',[50 50 width height]);
    if exist('theme','file')
        theme(fig,'light');     % the desktop may be in dark mode
    end
    layout = tiledlayout(fig,rows,columns,'TileSpacing','compact','Padding','compact');
    title(layout,heading,'FontWeight','bold','FontSize',13,'Color','#191919');
    subtitle(layout,subheading,'FontSize',10,'Color','#555555');
end

function ax = newAxes(layout)
    ax = nexttile(layout);
    hold(ax,'on');
    set(ax,'Color','w','XColor','#444444','YColor','#444444','Box','off', ...
        'TickDir','out','FontSize',10,'YGrid','on','GridColor','#bbbbbb', ...
        'GridAlpha',.5,'TickLabelInterpreter','none');
end

function addLegend(handles)
    lg = legend(handles,'Orientation','horizontal','NumColumns',3, ...
        'Interpreter','none','Box','off','TextColor','#191919','FontSize',10);
    lg.Layout.Tile = 'south';
end

function file = saveFigure(fig,folder,name)
    file = fullfile(char(folder),name);
    exportgraphics(fig,file,'Resolution',150,'BackgroundColor','white');
    close(fig);
end

function file = runtimeFigure(t,source,folder)
    styles = methodStyles();
    Ms = unique(t.M).';
    subheading = {'Points: mean over seeds; whiskers: smallest to largest seed. Logarithmic scale.'};
    if strcmp(source,'scaling')
        subheading{2} = 'Source: scaling runs (clean scenario).';
    else
        subheading{2} = 'Indicative only: not from the scaling runs, which give the timings to publish.';
    end
    [fig,layout] = newFigure(3,numel(Ms),max(850,520*numel(Ms)),950, ...
        'Solver time per control step by problem size',subheading);
    metrics = {'medianMs','Median';'p95Ms','95th percentile';'p99Ms','99th percentile'};
    for r = 1:size(metrics,1)
        for M = Ms
            ax = newAxes(layout);
            Ks = unique(t.K(t.M == M)).';
            handles = gobjects(0);
            for s = styles
                [mid,low,high] = deal(nan(size(Ks)));
                for i = 1:numel(Ks)
                    rows = t(t.M == M & t.K == Ks(i) & t.method == s.key,:);
                    if ~isempty(rows)
                        [mid(i),low(i),high(i)] = overSeeds(rows,metrics{r,1});
                    end
                end
                handles(end+1) = drawSeries(ax,(1:numel(Ks)) + .06*s.offset, ...
                    mid,low,high,s,s.line); %#ok<AGROW>
            end
            set(ax,'YScale','log','XTick',1:numel(Ks),'XTickLabel', ...
                compose('K = %d',Ks),'XLim',[.6 numel(Ks)+.4]);
            top = max([t.(metrics{r,1})(t.M == M); 100]);
            bottom = min(t.(metrics{r,1})(t.M == M & t.(metrics{r,1}) > 0));
            ylim(ax,[min([bottom/2; 50]) top*3]);
            yline(ax,100,'--','100 ms deadline','Color','#555555','LineWidth',1.5, ...
                'LabelHorizontalAlignment','left','HandleVisibility','off');
            title(ax,sprintf('%s, M = %d cell(s)',metrics{r,2},M),'Color','#191919');
            ylabel(ax,'solver time (ms)');
        end
    end
    xlabel(layout,'Number of xApps K','Color','#191919');
    addLegend(handles);
    file = saveFigure(fig,folder,'runtime.png');
end

function file = comparisonFigure(t,folder)
    styles = methodStyles();
    Ms = unique(t.M).';
    faults = ["spike","drift"];
    everything = ["clean","spike","drift","demand"];
    % column, heading, y label, factor to the shown unit, scenarios
    panels = { ...
        'meanDeviation','Mean deviation from the clean run','normalized action',1,faults
        'peakDeviation','Peak deviation from the clean run','normalized action',1,faults
        'TV','Total variation (TV) of the action','per step, normalized',1,everything
        'responseSteps','Response to the demand step','steps (0.1 s each)',1,"demand"
        'servedMean_bps','Served traffic','Mbit/s',1e-6,everything
        'bitsPerJ','Energy efficiency','kbit/J',1e-3,everything};
    [fig,layout] = newFigure(size(panels,1),numel(Ms),max(900,620*numel(Ms)),1700, ...
        'Method comparison', ...
        {'Points: mean over seeds; whiskers: smallest to largest seed. Lower deviation, TV and response are better.', ...
        'The QP objective is solved twice (quadprog and KKT), so those two points should coincide.'});
    for p = 1:size(panels,1)
        [metric,heading,unit,factor,scenarios] = panels{p,:};
        for M = Ms
            ax = newAxes(layout);
            present = scenarios(ismember(scenarios,t.scenario(t.M == M)));
            handles = gobjects(0);
            left = strings(0);      % seeds that never settled
            drawn = [];             % all values shown, for the axis limits
            for s = styles
                [mid,low,high] = deal(nan(size(present)));
                for i = 1:numel(present)
                    rows = t(t.M == M & t.scenario == present(i) & t.method == s.key,:);
                    if ~isempty(rows)
                        [mid(i),low(i),high(i)] = overSeeds(rows,metric);
                        missing = sum(isnan(rows.(metric)));
                        if strcmp(metric,'responseSteps') && missing > 0
                            left(end+1) = sprintf('%s %d of %d',s.key,missing,height(rows)); %#ok<AGROW>
                        end
                    end
                end
                handles(end+1) = drawSeries(ax,(1:numel(present)) + .13*s.offset, ...
                    factor*mid,factor*low,factor*high,s,'none'); %#ok<AGROW>
                drawn = [drawn, factor*low, factor*high]; %#ok<AGROW>
            end
            padLimits(ax,drawn);
            set(ax,'XTick',1:numel(present),'XTickLabel',cellstr(present), ...
                'XLim',[.5 max(1,numel(present))+.5]);
            ylabel(ax,unit);
            title(ax,sprintf('%s, M = %d, K = %s',heading,M, ...
                strjoin(string(unique(t.K(t.M == M))),'/')),'Color','#191919');
            if isempty(present)
                text(ax,.5,.5,'no runs of this scenario','Units','normalized', ...
                    'HorizontalAlignment','center','Color','#555555');
            elseif strcmp(metric,'responseSteps')
                note = strings(0);
                if any(drawn == 0)
                    note = "0 = the action never leaves the 0.05 band after the step";
                end
                if ~isempty(left)
                    note(end+1) = "Never settled, left out: " + strjoin(left,', '); %#ok<AGROW>
                end
                if ~isempty(note)
                    subtitle(ax,note,'FontSize',9,'Color','#555555','Interpreter','none');
                end
            end
        end
    end
    xlabel(layout,'Scenario','Color','#191919');
    addLegend(handles);
    file = saveFigure(fig,folder,'comparison.png');
end

function padLimits(ax,values)
% Room around the markers; no negative ticks, as no metric is below zero.
    values = values(isfinite(values));
    if isempty(values)
        return
    end
    pad = .1*(max(values) - min(values));
    if pad == 0
        pad = max(.1*max(values),.5);
    end
    ylim(ax,[min(values)-pad, max(values)+pad]);
    ticks = yticks(ax);
    yticks(ax,ticks(ticks >= 0));
end

function file = weightsFigure(t,folder)
    styles = methodStyles();
    weights = unique(t.faultyWeight).';
    [fig,layout] = newFigure(2,1,900,850, ...
        'Deviation against the weight of the faulty xApp', ...
        {'Spike scenario. Points: mean over seeds; whiskers: smallest to largest seed.', ...
        'Points are spread slightly sideways so that equal values stay visible.'});
    panels = {'meanDeviation','Mean deviation';'peakDeviation','Peak deviation'};
    step = min([diff(weights) .1]);
    for p = 1:2
        ax = newAxes(layout);
        handles = gobjects(0);
        for s = styles
            [mid,low,high] = deal(nan(size(weights)));
            for i = 1:numel(weights)
                rows = t(t.faultyWeight == weights(i) & t.method == s.key,:);
                if ~isempty(rows)
                    [mid(i),low(i),high(i)] = overSeeds(rows,panels{p,1});
                end
            end
            handles(end+1) = drawSeries(ax,weights + .12*step*s.offset, ...
                mid,low,high,s,s.line); %#ok<AGROW>
        end
        title(ax,panels{p,2},'Color','#191919');
        ylabel(ax,'normalized action');
    end
    xlabel(layout,'Weight of the faulty xApp','Color','#191919');
    addLegend(handles);
    file = saveFigure(fig,folder,'weights.png');
end
