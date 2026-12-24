function out = plot_A(folder)
% PLOT_A  Redraw Member A's figures from the saved summary.csv files.
%   out = plot_A(folder) reads every summary.csv below folder that run_batch
%   wrote and saves PNGs in folder:
%     runtime.png          median, p95 and p99 solver time by problem size,
%                          from the 'scaling' folders when there are any,
%                          otherwise from whatever sizes exist (marked as
%                          indicative);
%     comparison_M*K*.png  the methods against each other, one per problem
%                          size, light and congestion side by side (demand
%                          with congestion), from the other folders than
%                          'scaling' and 'weights';
%     weights.png          deviation against faulty weight, from 'weights', in
%                          closed loop and from the clean run's history.
%   A figure without data is not drawn. Points are means over seeds (of the
%   per-seed mean over scenarios), whiskers the smallest and largest seed.
%   Cases whose status is not 'ok' are left out of the means; every figure
%   names them, the fallbacks (also those of the paired clean runs), the solves
%   that stopped early and the missing values, or says there are none.
%   out.files lists the PNGs; out.notes, out.used and out.subtitles hold, in
%   the same order, that note, the summary rows that entered the means and the
%   whole text under the title of each figure.
%   out.timingSource is 'scaling' or 'other'.
%   Error plot_A:NoData when there is no batch summary.csv.

    [data,group] = readSummaries(folder);
    figures = cell(0,4);    % file, note, rows used, subtitle

    timingSource = 'scaling';
    timing = data(group == "scaling",:);
    if isempty(timing)
        timingSource = 'other';
        timing = data(group == "base",:);
        if isempty(timing)
            timing = data;
        end
    end
    [figures{end+1,1:4}] = runtimeFigure(timing,timingSource,folder);

    base = data(group == "base",:);
    sizes = unique(base(:,{'M','K'}),'rows');
    for i = 1:height(sizes)
        t = base(base.M == sizes.M(i) & base.K == sizes.K(i),:);
        [figures{end+1,1:4}] = comparisonFigure(t,folder);
    end
    weights = data(group == "weights" & data.scenario == "spike",:);
    if ~isempty(weights)
        [figures{end+1,1:4}] = weightsFigure(weights,folder);
    end
    out = struct('files',{figures(:,1)},'notes',{figures(:,2)}, ...
        'used',{figures(:,3)},'subtitles',{figures(:,4)}, ...
        'timingSource',timingSource);
end

function [data,group] = readSummaries(folder)
% All batch summaries below folder; group is 'base', 'scaling' or 'weights',
% taken from the folder names.
    found = dir(fullfile(folder,'**','summary.csv'));
    needed = {'M','K','T','faultyWeight','seed','scenario','method','meanDeviation', ...
        'peakDeviation','TV','medianMs','p95Ms','p99Ms','bitsPerJ', ...
        'responseSteps','servedMean_bps','load','status','fallbackCount', ...
        'stepDeviation','cleanFallbackCount','incompleteCount'};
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

function [file,note,used,subheading] = runtimeFigure(t,source,folder)
    styles = methodStyles();
    used = t(t.status == "ok",:);
    note = failureNote(t,{'medianMs',[];'p95Ms',[];'p99Ms',[]});
    Ms = unique(t.M).';
    subheading = [ ...
        "Points: mean over seeds of each seed's median, 95th or 99th percentile step time" + ...
        " (averaged over its scenarios)."
        "Whiskers: smallest to largest seed. Logarithmic scale."];
    if strcmp(source,'scaling')
        subheading(end+1) = "Source: scaling runs (clean scenario).";
    else
        subheading(end+1) = ...
            "Indicative only: not from the scaling runs, which give the timings to publish.";
    end
    if ~strcmp(source,'scaling') && any(used.load == "light") && any(used.load ~= "light")
        subheading(end+1) = "Points pool both loads (light and congestion, with its demand runs).";
    end
    subheading = strjoin([subheading; wrapText(note)],newline);
    [fig,layout] = newFigure(3,numel(Ms),max(900,560*numel(Ms)),1000, ...
        "Solver time per control step by problem size",subheading);
    metrics = {'medianMs','Median';'p95Ms','95th percentile';'p99Ms','99th percentile'};
    for r = 1:size(metrics,1)
        for M = Ms
            ax = newAxes(layout);
            Ks = unique(t.K(t.M == M)).';
            handles = gobjects(0);
            drawn = 100;    % the deadline line is always in view
            for s = styles
                [mid,low,high] = deal(nan(size(Ks)));
                for i = 1:numel(Ks)
                    rows = used(used.M == M & used.K == Ks(i) & used.method == s.key,:);
                    if ~isempty(rows)
                        [mid(i),low(i),high(i)] = overSeeds(rows,metrics{r,1});
                    end
                end
                handles(end+1) = drawSeries(ax,(1:numel(Ks)) + .06*s.offset, ...
                    mid,low,high,s,s.line); %#ok<AGROW>
                drawn = [drawn, low, high]; %#ok<AGROW>
            end
            set(ax,'YScale','log','XTick',1:numel(Ks),'XTickLabel', ...
                compose('K = %d',Ks),'XLim',[.6 numel(Ks)+.4]);
            drawn = drawn(drawn > 0);
            ylim(ax,[min([drawn/2 50]) max(drawn)*3]);
            yline(ax,100,'--','100 ms deadline','Color','#555555','LineWidth',1.5, ...
                'LabelHorizontalAlignment','left','HandleVisibility','off');
            title(ax,sprintf('%s, %s',metrics{r,2},cellsText(M)),'Color','#191919');
            ylabel(ax,'solver time (ms)');
            if r == size(metrics,1)
                xlabel(ax,'number of xApps K');
            end
        end
    end
    addLegend(handles);
    file = saveFigure(fig,folder,'runtime.png');
end

function [file,note,used,subheading] = comparisonFigure(t,folder)
% One problem size; one column per load, demand with congestion.
    styles = methodStyles();
    used = t(t.status == "ok",:);
    column = t.load;
    column(t.load == "step") = "congestion";
    loads = ["light","congestion"];
    loads = loads(ismember(loads,column));
    usedColumn = used.load;
    usedColumn(used.load == "step") = "congestion";

    faults = ["spike","drift"];
    everything = ["clean","spike","drift","demand"];
    % column, heading, y label, factor to the shown unit, scenarios
    panels = { ...
        'meanDeviation','Mean deviation from the clean run','normalized action',1,faults
        'peakDeviation','Peak deviation from the clean run','normalized action',1,faults
        'TV','Total variation of the action','per step, normalized',1,everything
        'servedMean_bps','Served traffic','Mbit/s',1e-6,everything
        'bitsPerJ','Energy efficiency','kbit/J',1e-3,everything};
    % The response panel is one line of text when all its values are equal.
    checks = panels(:,[1 5]);
    response = t.responseSteps(t.scenario == "demand" & t.status == "ok");
    responseLine = strings(0,1);
    if ~isempty(response)
        checks(end+1,:) = {'responseSteps',"demand"};
        if all(isnan(response))
            responseLine = "Response to the demand step: never settled for any method or seed.";
        elseif all(response == response(1))
            responseLine = sprintf(['Response to the demand step: %g steps for every ' ...
                'method and seed (0 = never leaves the 0.05 band).'],response(1));
        else
            panels(end+1,:) = {'responseSteps','Response to the demand step', ...
                'steps (0.1 s each)',1,"demand"};
        end
    end
    note = failureNote(t,checks);

    subheading = strjoin([ ...
        "Points: mean over seeds; whiskers: smallest to largest seed. Lower deviation and response are better."
        runLengthText(t)
        "Total variation is how much the action moves per step; less movement can also mean ignoring a real change."
        "quadprog and KKT solve one QP objective, so their points should coincide."
        responseLine
        wrapText(note)],newline);
    [fig,layout] = newFigure(size(panels,1),numel(loads),max(1000,650*numel(loads)), ...
        280*size(panels,1)+260, ...
        sprintf("Method comparison, %s, K = %d",cellsText(t.M(1)),t.K(1)),subheading);
    for p = 1:size(panels,1)
        [metric,heading,unit,factor,scenarios] = panels{p,:};
        axesOfRow = gobjects(0);
        values = cell(0,1);
        remarks = cell(0,1);
        for load = loads
            ax = newAxes(layout);
            present = scenarios(ismember(scenarios,t.scenario(column == load)));
            title(ax,sprintf('%s, %s load',heading,load),'Color','#191919');
            if isempty(present)     % e.g. no demand runs at light load
                axis(ax,'off');
                text(ax,.5,.5,"no " + strjoin(scenarios,' or ') + " scenario at this load", ...
                    'Units','normalized','HorizontalAlignment','center','Color','#555555');
                continue
            end
            handles = gobjects(0);
            drawn = [];
            for s = styles
                [mid,low,high] = deal(nan(size(present)));
                for i = 1:numel(present)
                    rows = used(usedColumn == load & used.scenario == present(i) ...
                        & used.method == s.key,:);
                    if ~isempty(rows)
                        [mid(i),low(i),high(i)] = overSeeds(rows,metric);
                    end
                end
                handles(end+1) = drawSeries(ax,(1:numel(present)) + .13*s.offset, ...
                    factor*mid,factor*low,factor*high,s,'none'); %#ok<AGROW>
                drawn = [drawn, factor*low, factor*high]; %#ok<AGROW>
            end
            set(ax,'XTick',1:numel(present),'XTickLabel',cellstr(present), ...
                'XLim',[.5 numel(present)+.5]);
            if p == size(panels,1)
                xlabel(ax,'scenario');
            end
            remark = strings(0,1);
            if endsWith(metric,'Deviation') && any(t.method == "priority")
                remark = "priority ignores the faulty xApp at default weights; see the weight figure";
            end
            axesOfRow(end+1) = ax; %#ok<AGROW>
            values{end+1} = drawn; %#ok<AGROW>
            remarks{end+1} = remark; %#ok<AGROW>
        end
        setRowLimits(axesOfRow,values,unit,remarks);
    end
    addLegend(handles);
    file = saveFigure(fig,folder,sprintf('comparison_M%dK%d.png',t.M(1),t.K(1)));
end

function [file,note,used,subheading] = weightsFigure(t,folder)
    styles = methodStyles();
    used = t(t.status == "ok",:);
    note = failureNote(t,{'meanDeviation',[];'stepDeviation',[];'peakDeviation',[]});
    weights = unique(t.faultyWeight).';
    loads = ["light","congestion"];
    loads = loads(ismember(loads,t.load));
    subheading = strjoin([ ...
        "Spike scenario. Points: mean over seeds; whiskers: smallest to largest seed."
        runLengthText(t)
        "Closed loop: a run goes on from its own past actions. " + ...
        "Single step: each step starts from the clean run's previous action, so no fault is remembered."
        "The weights are evenly spaced categories, not a linear axis; points sit side by side. Each row has its own y range."
        wrapText(note)],newline);
    [fig,layout] = newFigure(3,numel(loads),max(1000,650*numel(loads)),1150, ...
        sprintf("Deviation against the weight of the faulty xApp, %s, K = %s", ...
        strjoin(arrayfun(@cellsText,unique(t.M).'),' and '), ...
        strjoin(string(unique(t.K)),'/')),subheading);
    panels = {'meanDeviation','Mean deviation, closed loop'
        'stepDeviation','Mean deviation, single step'
        'peakDeviation','Peak deviation, closed loop'};
    for p = 1:size(panels,1)
        axesOfRow = gobjects(0);
        values = cell(0,1);
        for load = loads
            ax = newAxes(layout);
            handles = gobjects(0);
            drawn = [];
            for s = styles
                [mid,low,high] = deal(nan(size(weights)));
                for i = 1:numel(weights)
                    rows = used(used.load == load & used.faultyWeight == weights(i) ...
                        & used.method == s.key,:);
                    if ~isempty(rows)
                        [mid(i),low(i),high(i)] = overSeeds(rows,panels{p,1});
                    end
                end
                handles(end+1) = drawSeries(ax,(1:numel(weights)) + .15*s.offset, ...
                    mid,low,high,s,'none'); %#ok<AGROW>
                drawn = [drawn, low, high]; %#ok<AGROW>
            end
            set(ax,'XTick',1:numel(weights),'XTickLabel',compose('%g',weights), ...
                'XLim',[.5 numel(weights)+.5]);
            title(ax,sprintf('%s, %s load',panels{p,2},load),'Color','#191919');
            if p == size(panels,1)
                xlabel(ax,'weight of the faulty xApp');
            end
            axesOfRow(end+1) = ax; %#ok<AGROW>
            values{end+1} = drawn; %#ok<AGROW>
        end
        setRowLimits(axesOfRow,values,'normalized action',cell(size(values)));
    end
    addLegend(handles);
    file = saveFigure(fig,folder,'weights.png');
end

function text = runLengthText(t)
    text = sprintf("T = %s steps, %s. Mean deviation of a one-step spike shrinks as 1/T " + ...
        "once its effect has passed: compare spikes by peak deviation.",strjoin(string(unique(t.T)),'/'), ...
        counted(numel(unique(t.seed)),"seed"));
end

function note = failureNote(t,checks)
% What a reader must know about the cases behind a figure. checks lists the
% plotted metrics and, for each, its scenarios ([] = all). A case is one seed
% and scenario.
    parts = strings(0,1);
    for s = methodStyles()
        rows = t(t.method == s.key,:);
        ok = rows.status == "ok";
        said = strings(0,1);
        for status = unique(rows.status(~ok)).'
            hit = rows.status == status;
            said(end+1) = sprintf('%s %s (left out; %s)', ...
                counted(sum(hit),"case"),status,placesText(rows(hit,:))); %#ok<AGROW>
        end
        fallback = ok & rows.fallbackCount > 0;
        if any(fallback)
            said(end+1) = sprintf('%s in %s (kept in the means; %s)', ...
                counted(sum(rows.fallbackCount(fallback)),"fallback step"), ...
                counted(sum(fallback),"case"),placesText(rows(fallback,:))); %#ok<AGROW>
        end
        cleanFallback = ok & rows.cleanFallbackCount > 0;
        if any(cleanFallback)
            said(end+1) = sprintf('%s in the paired clean run of %s (kept in the means; %s)', ...
                counted(sum(rows.cleanFallbackCount(cleanFallback)),"fallback step"), ...
                counted(sum(cleanFallback),"case"),placesText(rows(cleanFallback,:))); %#ok<AGROW>
        end
        incomplete = ok & rows.incompleteCount > 0;
        if any(incomplete)
            said(end+1) = sprintf('%s stopped early in %s (kept in the means; %s)', ...
                counted(sum(rows.incompleteCount(incomplete)),"solve"), ...
                counted(sum(incomplete),"case"),placesText(rows(incomplete,:))); %#ok<AGROW>
        end
        for c = 1:size(checks,1)
            [metric,scenarios] = checks{c,:};
            wanted = ok;
            if ~isempty(scenarios)
                wanted = ok & ismember(rows.scenario,scenarios);
            end
            lost = wanted & isnan(rows.(metric));
            if any(lost)
                said(end+1) = sprintf('%s missing in %s (left out; %s)', ...
                    metric,counted(sum(lost),"case"),placesText(rows(lost,:))); %#ok<AGROW>
            end
        end
        if ~isempty(said)
            parts(end+1) = s.key + ": " + strjoin(said,', '); %#ok<AGROW>
        end
    end
    if isempty(parts)
        note = "No failures or fallbacks.";
    else
        note = "Failures and gaps (a case is one seed and scenario). " + strjoin(parts,'; ') + ".";
    end
end

function text = counted(n,word)
    text = sprintf("%d %s",n,word);
    if n ~= 1
        text = text + "s";
    end
end

function text = placesText(rows)
% The load and scenario of the cases, with a count each when there are several.
    place = rows.load + " " + rows.scenario;
    place(rows.scenario == "demand") = "demand";     % its load is its own
    order = ["light "+["clean","spike","drift"], ...
        "congestion "+["clean","spike","drift"], "demand"];
    order = order(ismember(order,place));
    if numel(order) > 1
        order = arrayfun(@(p) p + " " + sum(place == p),order);
    end
    text = strjoin(order,', ');
end

function lines = wrapText(note)
    lines = strtrim(string(regexp(char(note),'.{1,115}(\s+|$)|\S+\s*','match'))).';
end

function s = cellsText(M)
    if M == 1
        s = "1 cell";
    else
        s = sprintf("%d cells",M);
    end
end

function setRowLimits(axesOfRow,values,unit,remarks)
% One y range for the panels of a row, which are compared across loads,
% unless that would squeeze one of them to less than 15% of the height.
    everything = [values{:}];
    span = @(v) max([v(isfinite(v)) -Inf]) - min([v(isfinite(v)) Inf]);
    spans = cellfun(span,values);
    shared = all(~(spans > 0) | spans >= .15*span(everything));
    for i = 1:numel(axesOfRow)
        ax = axesOfRow(i);
        shown = values{i};
        if shared
            shown = everything;
        end
        lower = padLimits(ax,shown);
        label = string(unit);
        if lower > 0
            label = label + " (axis not from 0)";
        end
        ylabel(ax,label);
        remark = remarks{i};
        if ~shared && numel(axesOfRow) > 1
            remark = [remark; "own y range: not comparable by eye with the other load"]; %#ok<AGROW>
        end
        if ~isempty(remark)
            subtitle(ax,remark,'FontSize',9,'Color','#555555','Interpreter','none');
        end
    end
end

function lower = padLimits(ax,values)
% Room around the markers; no negative ticks, as no metric is below zero.
    lower = 0;
    values = values(isfinite(values));
    if isempty(values)
        return
    end
    % At least 2% of the value, so that seed noise does not fill the panel.
    pad = max(.1*(max(values) - min(values)), .02*max(values));
    if pad == 0
        pad = .5;
    end
    lower = min(values) - pad;
    ylim(ax,[lower, max(values)+pad]);
    ticks = yticks(ax);
    yticks(ax,ticks(ticks >= 0));
end
