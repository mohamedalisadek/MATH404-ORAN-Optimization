function run_C_verification()
% RUN_C_VERIFICATION  Execute Member C MATLAB verification and export evidence
%   (CSV, MAT, test log, and light-theme comparison figure) under results/C/.
%   Usage from MATLAB project root:
%       addpath('qp','tests'); run_C_verification

    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(fullfile(root, 'qp'), fullfile(root, 'tests'));

    outDir = fullfile(root, 'results', 'C');
    if ~exist(outDir, 'dir')
        mkdir(outDir);
    end

    logPath = fullfile(outDir, 'test_C_log.txt');
    if exist(logPath, 'file'), delete(logPath); end
    diary(logPath);
    try
        stats = test_C();
    catch ME
        diary off;
        rethrow(ME);
    end
    diary off;

    T = struct2table(stats.rows);
    writetable(T, fullfile(outDir, 'c_verification_cases.csv'));

    matlabVersion = stats.matlabVersion;
    save(fullfile(outDir, 'c_verification_results.mat'), 'stats', 'T', 'matlabVersion');

    % Light-theme high-contrast figure for report readability
    fig = createLightFigure([100, 100, 1120, 440]);
    tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    % Subplot 1: Action difference & KKT residuals across 80 random cases
    ax1 = nexttile;
    set(ax1, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
    hold(ax1, 'on');
    idx = 1:height(T);
    semilogy(ax1, idx, max(T.kktMaxRes, 1e-17), '-o', 'LineWidth', 1.2, 'MarkerSize', 3.5, ...
        'DisplayName', 'Analytical KKT max residual');
    semilogy(ax1, idx, max(T.origKktMaxRes, 1e-17), '--', 'LineWidth', 1.3, ...
        'DisplayName', 'Lifted 5-group KKT max residual');
    if stats.hasQuadprog
        semilogy(ax1, idx, max(T.xDiffInf, 1e-17), '-s', 'LineWidth', 1.1, 'MarkerSize', 3.2, ...
            'DisplayName', '||x_{quadprog} - x_{KKT}||_\infty');
    end
    yline(ax1, 1e-8, ':r', 'LineWidth', 1.1, 'DisplayName', 'KKT tol (1e-8)');
    yline(ax1, 1e-6, '-.k', 'LineWidth', 1.0, 'DisplayName', 'Action tol (1e-6)');
    set(ax1, 'YScale', 'log');
    ylim(ax1, [1e-17, 1e-4]);
    grid(ax1, 'on');
    xlabel(ax1, 'Random test case index (M \in \{1,3\}, N \in \{2,3\})', 'Color', 'k');
    ylabel(ax1, 'Infinity-norm discrepancy / residual', 'Color', 'k');
    title(ax1, 'Pure-QP Accuracy & KKT Residuals (80 MATLAB Cases)', 'Color', 'k');
    leg1 = legend(ax1, 'Location', 'best');
    set(leg1, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', [0.7 0.7 0.7]);

    % Subplot 2: Runtime comparison per solve (ms)
    ax2 = nexttile;
    set(ax2, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
    hold(ax2, 'on');
    plot(ax2, idx, T.kktMs, '-', 'LineWidth', 1.4, 'DisplayName', 'Analytical KKT (solve\_kkt)');
    if stats.hasQuadprog
        plot(ax2, idx, T.qpMs, '--', 'LineWidth', 1.4, 'DisplayName', 'Numerical QP (quadprog)');
    end
    grid(ax2, 'on');
    xlabel(ax2, 'Random test case index (after 1 warm-up call)', 'Color', 'k');
    ylabel(ax2, 'Measured solver runtime (ms)', 'Color', 'k');
    title(ax2, 'Per-Step Pure-QP Solver Runtime Comparison', 'Color', 'k');
    leg2 = legend(ax2, 'Location', 'best');
    set(leg2, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', [0.7 0.7 0.7]);

    exportgraphics(fig, fullfile(outDir, 'c_verification_summary.png'), 'Resolution', 200, 'BackgroundColor', 'white');
    close(fig);

    fprintf('Saved Member C verification artifacts to %s\n', outDir);
end

function fig = createLightFigure(pos)
    try
        fig = figure('Visible', 'off', 'Theme', 'light', 'Color', 'w', 'Position', pos);
    catch
        fig = figure('Visible', 'off', 'Color', 'w', 'Position', pos);
    end
end
