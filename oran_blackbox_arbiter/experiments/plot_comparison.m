function plot_comparison(out)
% PLOT_COMPARISON  Redraw the figures of results/extra from the saved tables.
%   plot_comparison(out) reads faults_*.csv and solver_comparison.csv in the
%   folder out and writes faults.png and solver_time.png. No solver runs.

    ink = [.1 .1 .1];
    shade = struct('lp', [.15 .15 .15], 'lp_fill', [.5 .5 .5], 'qp', [.8 .8 .8]);
    label = struct('lp', 'LP', 'lp_fill', 'LP + fill', 'qp', 'QP');

    fig = newFigure([1100 620]);
    tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    apps = ["throughput" "energy" "fairness"];
    for traffic = ["heavy" "light"]
        T = readtable(fullfile(out, "faults_M1_" + traffic + ".csv"), 'TextType', 'string');
        for asks = ["everything" "nothing"]
            ax = nexttile;
            hold(ax, 'on');
            Y = zeros(3, 3);
            names = fieldnames(shade);
            for m = 1:3
                for k = 1:3
                    keep = T.method == names{m} & T.faultyXapp == k & T.asks == asks;
                    Y(k, m) = mean(T.peakShift(keep));
                end
            end
            b = bar(ax, Y, 'EdgeColor', ink, 'LineWidth', .5);
            for m = 1:3
                b(m).FaceColor = shade.(names{m});
                b(m).DisplayName = label.(names{m});
            end
            set(ax, 'XTick', 1:3, 'XTickLabel', apps, 'YGrid', 'on', 'Color', 'w', ...
                'XColor', ink, 'YColor', ink);
            ylim(ax, [0 .33]);
            title(ax, sprintf('%s traffic, xApp asks for %s', capital(traffic), asks), 'Color', ink);
            ylabel(ax, 'Largest shift per coordinate');
            if traffic == "heavy" && asks == "everything"
                legend(ax, 'Location', 'northwest', 'TextColor', ink, 'Color', 'w');
            end
        end
    end
    exportgraphics(fig, fullfile(out, 'faults.png'), 'Resolution', 200);
    close(fig);

    S = readtable(fullfile(out, 'solver_comparison.csv'), 'TextType', 'string');
    solvers = ["lp_linprog" "lp_price" "qp_quadprog" "qp_kkt"];
    text = ["LP, linprog" "LP, prices" "QP, quadprog" "QP, KKT"];
    styles = {'-o', '-s', '--^', '--d'};
    fig = newFigure([720 420]);
    ax = axes(fig);
    hold(ax, 'on');
    for m = 1:4
        R = S(S.solver == solvers(m), :);
        plot(ax, 1:height(R), R.median_ms, styles{m}, 'Color', ink, 'LineWidth', 1.4, ...
            'MarkerFaceColor', [1 1 1]*(m > 2), 'DisplayName', text(m));
    end
    yline(ax, 100, ':', '100 ms interval', 'Color', ink, 'HandleVisibility', 'off');
    set(ax, 'YScale', 'log', 'XTick', 1:height(R), 'XTickLabel', "M = " + R.M + ", K = " + R.K, ...
        'YGrid', 'on', 'Color', 'w', 'XColor', ink, 'YColor', ink);
    xlim(ax, [.8 height(R) + .2]);
    ylim(ax, [.1 200]);
    ylabel(ax, 'Median time per decision (ms, log scale)');
    legend(ax, 'Location', 'eastoutside', 'TextColor', ink, 'Color', 'w');
    exportgraphics(fig, fullfile(out, 'solver_time.png'), 'Resolution', 200);
    close(fig);
end

function fig = newFigure(sz)
    fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 sz]);
    if isprop(fig, 'Theme'), fig.Theme = 'light'; end      % R2025a and later may start dark
end

function s = capital(s)
    s = upper(extractBefore(s, 2)) + extractAfter(s, 1);
end
