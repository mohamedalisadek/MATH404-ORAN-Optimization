% PLOT_FAULT_SWEEP  Draw fault_sweep.png from fault_sweep.csv (no solver calls).
here = fileparts(mfilename('fullpath'));
T = readtable(fullfile(here, 'fault_sweep.csv'));
blue = [37 125 224]/255;  orange = [244 114 48]/255;  gray = [.4 .4 .4];

fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1100 430]);
if isprop(fig, 'Theme'), fig.Theme = 'light'; end   % R2025a and later may start dark
tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

A = T(T.healthySpread == 0, :);
low = A.faultyWeight <= .5;
nexttile; hold on; grid on;
plot(A.faultyWeight(low), A.lpDeviation(low), '-o', 'Color', blue, 'MarkerFaceColor', blue, ...
    'MarkerSize', 4, 'LineWidth', 1.8, 'DisplayName', 'LP (absolute loss)');
plot(A.faultyWeight(~low), A.lpDeviation(~low), '-o', 'Color', blue, 'MarkerFaceColor', blue, ...
    'MarkerSize', 4, 'LineWidth', 1.8, 'HandleVisibility', 'off');
plot(A.faultyWeight, A.qpDeviation, '-', 'Color', orange, 'LineWidth', 1.8, 'DisplayName', 'QP (squared loss)');
xline(.5, '--', 'Color', gray, 'HandleVisibility', 'off');
ylim([0 .55]); xlabel('Weight of the faulty xApp'); ylabel('||x_{fault} - x_{clean}||_1 (normalized)');
title('Healthy xApps agree exactly'); legend('Location', 'northwest');

B = T(T.healthySpread > 0, :);
low = B.faultyWeight <= .5;
nexttile; hold on; grid on;
plot(B.faultyWeight(low), B.lpDistanceFromReference(low), '-o', 'Color', blue, 'MarkerFaceColor', blue, ...
    'MarkerSize', 4, 'LineWidth', 1.8, 'DisplayName', 'LP, measured');
plot(B.faultyWeight(~low), B.lpDistanceFromReference(~low), '-o', 'Color', blue, 'MarkerFaceColor', blue, ...
    'MarkerSize', 4, 'LineWidth', 1.8, 'HandleVisibility', 'off');
plot(B.faultyWeight, B.lpBound, ':', 'Color', gray, 'LineWidth', 2, 'DisplayName', 'Proved bound (below 0.5)');
xline(.5, '--', 'Color', gray, 'HandleVisibility', 'off');
ylim([0 .55]); xlabel('Weight of the faulty xApp'); ylabel('||x_{fault} - x_0||_1 (normalized)');
title('Healthy xApps differ by \pm0.02'); legend('Location', 'northwest');

exportgraphics(fig, fullfile(here, 'fault_sweep.png'), 'Resolution', 200);
close(fig);
