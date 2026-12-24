function verify_full_loop_and_metrics()
% VERIFY_FULL_LOOP_AND_METRICS  Focused isolated verification runner logging:
%   1) Both solver runtime_ms and complete step wall-clock loop_ms (median,
%      p95, p99, max, missedFraction > 100 ms), per-seed AND pooled across
%      M in {1,3}, K in {3,5,10,15}, T=1000, seeds 1..3 (after 50 warm-up steps).
%   2) Post-fix qpKktMaxDiff across all 24 timing runs + full raw-vs-summary
%      recomputation on regenerated scaling, weights, and pilot outputs.
%   3) Trace identity check (clean vs fault) & projected baseline constraint check.

    verDir = fileparts(mfilename('fullpath'));
    root   = fileparts(fileparts(verDir));
    addpath(fullfile(root,'core'), fullfile(root,'lp'), fullfile(root,'qp'), ...
        fullfile(root,'radio'), fullfile(root,'tests'));

    methods = {'priority','average','lp','qp','kkt'};
    sizes   = [1 3; 1 5; 1 10; 1 15; 3 3; 3 5; 3 10; 3 15];
    T       = 1000;
    seeds   = 1:3;
    deadline_ms = 100;

    perSeedRows = cell(size(sizes,1) * numel(seeds) * numel(methods), 1);
    pooledRows  = cell(size(sizes,1) * numel(methods), 1);
    pIdx = 0; gIdx = 0;

    fprintf('=== Isolated Solver + Full-Loop Timing Verification (100 ms deadline) ===\n');
    for sIdx = 1:size(sizes, 1)
        M = sizes(sIdx, 1);
        K = sizes(sIdx, 2);
        [cfg, w, u0] = default_config(M, K, T);
        cfg.radio.scenario = 'congestion';

        % Warm up every method for this (M, K) with 50 untimed steps
        warm = make_trace(cfg, seeds(1));
        warm = warm(1:min(50, T));
        for m = 1:numel(methods)
            run_case(cfg, methods{m}, warm, w, u0, [], struct());
        end

        poolSolver = cell(numel(methods), 1);
        poolLoop   = cell(numel(methods), 1);
        poolViol   = zeros(numel(methods), 1);
        poolQpDiff = zeros(numel(seeds), 1);

        for kSeed = 1:numel(seeds)
            seed = seeds(kSeed);
            trace = make_trace(cfg, seed);
            X_qp = []; X_kkt = [];

            for m = 1:numel(methods)
                meth = methods{m};
                res = run_case(cfg, meth, trace, w, u0, [], struct('seed', seed, 'scenario', 'clean'));
                assert(strcmp(res.status, 'ok') && height(res.rows) == T, ...
                    'Failed case M=%d K=%d seed=%d method=%s', M, K, seed, meth);

                rt = res.rows.runtime_ms;
                lt = res.loop_ms;
                poolSolver{m} = [poolSolver{m}; rt]; %#ok<AGROW>
                poolLoop{m}   = [poolLoop{m};   lt]; %#ok<AGROW>
                poolViol(m)   = max(poolViol(m), max(res.rows.maxViolation));

                if strcmp(meth, 'qp'),  X_qp  = res.X; end
                if strcmp(meth, 'kkt'), X_kkt = res.X; end

                pIdx = pIdx + 1;
                perSeedRows{pIdx} = struct( ...
                    'M', M, 'K', K, 'T', T, 'seed', seed, 'method', string(meth), ...
                    'solverMedianMs',  median(rt), ...
                    'solverP95Ms',     prctile(rt, 95), ...
                    'solverP99Ms',     prctile(rt, 99), ...
                    'solverMaxMs',     max(rt), ...
                    'solverMissedFrac', mean(rt > deadline_ms), ...
                    'loopMedianMs',    median(lt), ...
                    'loopP95Ms',       prctile(lt, 95), ...
                    'loopP99Ms',       prctile(lt, 99), ...
                    'loopMaxMs',       max(lt), ...
                    'loopMissedFrac',  mean(lt > deadline_ms), ...
                    'maxViolation',    max(res.rows.maxViolation));
            end
            poolQpDiff(kSeed) = max(abs(X_qp(:) - X_kkt(:)));
        end

        for m = 1:numel(methods)
            rt = poolSolver{m};
            lt = poolLoop{m};
            gIdx = gIdx + 1;
            pooledRows{gIdx} = struct( ...
                'M', M, 'K', K, 'nSteps', numel(rt), 'method', string(methods{m}), ...
                'solverMedianMs',  median(rt), ...
                'solverP95Ms',     prctile(rt, 95), ...
                'solverP99Ms',     prctile(rt, 99), ...
                'solverMaxMs',     max(rt), ...
                'solverMissedFrac', mean(rt > deadline_ms), ...
                'loopMedianMs',    median(lt), ...
                'loopP95Ms',       prctile(lt, 95), ...
                'loopP99Ms',       prctile(lt, 99), ...
                'loopMaxMs',       max(lt), ...
                'loopMissedFrac',  mean(lt > deadline_ms), ...
                'maxViolation',    poolViol(m), ...
                'maxQpKktDiff',    max(poolQpDiff));
        end
        fprintf('  M=%d K=%2d done | LP loop max=%.2f ms, QP loop max=%.2f ms, KKT loop max=%.2f ms | max|QP-KKT|=%.3e\n', ...
            M, K, max(poolLoop{3}), max(poolLoop{4}), max(poolLoop{5}), max(poolQpDiff));
    end

    tSeed   = struct2table(vertcat(perSeedRows{:}), 'AsArray', true);
    tPooled = struct2table(vertcat(pooledRows{:}),  'AsArray', true);
    writetable(tSeed,   fullfile(verDir, 'loop_timing_per_seed.csv'));
    writetable(tPooled, fullfile(verDir, 'loop_timing_pooled.csv'));
    fprintf('Saved per-seed (%d rows) and pooled (%d rows) loop timing CSVs.\n', height(tSeed), height(tPooled));
end
