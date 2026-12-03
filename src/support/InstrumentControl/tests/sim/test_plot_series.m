function test_plot_series()
    %% test_plot_series  —  which gain patterns the 2D/3D plots can show
    %
    % antennaPlotSeries turns loaded results into the patterns listed in the
    % Plot tab's Gain dropdown: each gain column of a 2-port file, each
    % AUT <-> reference path of an n-port file, or the insertion loss as a
    % relative pattern when there is no gain data. NO hardware. Run with:
    %   test_plot_series
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    addpath(genpath(fullfile(here, '..', '..', '..')));   % .../support/*

    fprintf("=== plot series checks ===\n");

    %% 1. Legacy file: one series per gain column with data
    th = [-90; 0; 90];  n = numel(th);
    L = table(th, zeros(n, 1), 2000 * ones(n, 1), [1; 5; 1], [2; 6; 2], -20 * ones(n, 1), ...
        -30 * ones(n, 1), 'VariableNames', {'Thetadeg', 'Phideg', 'FrequencyMHz', 'GaindBi', ...
        'AbsoluteGaindBi', 'ReturnLossdB', 'InsertionLossdB'});
    s = antennaPlotSeries(L);
    assert(isequal([s.Label], ["Gain (dBi)", "Absolute Gain (dBi)"]), "legacy gain columns not listed");
    assert(isequal(s(2).Data.Value, [2; 6; 2]) && ~s(1).Relative, "legacy series values wrong");

    %% 2. Legacy file without a reference: insertion loss, marked relative
    L.GaindBi(:) = NaN;  L.AbsoluteGaindBi(:) = NaN;
    s = antennaPlotSeries(L);
    assert(isscalar(s) && s.Relative && contains(s.Label, "relative"), "no-gain fallback missing");
    assert(isequal(s.Data.Value, -30 * ones(n, 1)), "fallback should plot insertion loss");
    fprintf("PASS  legacy files list each gain column, or insertion loss when gain is empty\n");

    %% 3. n-port file with two references: one series per gain path
    pm = PortMap(4);
    pm.setPort(1, "Transmitter", "Reference");
    pm.setPort(2, "Transmitter", "Reference");
    pm.setPort(3, "Receiver",    "AUT");
    refGains = containers.Map('KeyType', 'double', 'ValueType', 'any');
    refGains(1) = struct('freqHz', [1e9; 3e9], 'gaindBi', [10; 10]);
    refGains(2) = struct('freqHz', [1e9; 3e9], 'gaindBi', [8; 8]);
    T = createNPortResultsTable();
    for phi = [0 90]
        for t = [-90 0 90]
            S = containers.Map('KeyType', 'char', 'ValueType', 'any');
            for nm = pm.sparamsNeeded()
                S(char(nm)) = 0.1;
            end
            S('S31') = 0.02 + 0.01 * (phi == 0);    % H reference strong at phi = 0
            S('S32') = 0.02 + 0.01 * (phi == 90);   % V reference strong at phi = 90
            q = computeNPortQuantities(2e9, S, pm, 1.2, refGains);
            T = appendNPortRows(T, t, phi, q);
        end
    end
    s = antennaPlotSeries(T);
    assert(isequal([s.Label], ["S31 Gain (dBi)", "S32 Gain (dBi)"]), "n-port gain paths not listed");
    d31 = s(1).Data;  d32 = s(2).Data;
    assert(all(d31.Value(d31.Phideg == 0) > d31.Value(d31.Phideg == 90)), "S31 should peak at phi = 0");
    assert(all(d32.Value(d32.Phideg == 90) > d32.Value(d32.Phideg == 0)), "S32 should peak at phi = 90");
    assert(all(isfinite(d31.ReturnLossdB)), "each path should carry its driven port's return loss");
    fprintf("PASS  n-port files list one gain pattern per reference path\n");

    %% 4. n-port without reference gain: each path's insertion loss, relative
    q = computeNPortQuantities(2e9, S, pm, 1.2, containers.Map('KeyType', 'double', 'ValueType', 'any'));
    T2 = appendNPortRows(createNPortResultsTable(), 0, 0, q);
    s = antennaPlotSeries(T2);
    assert(numel(s) == 2 && all([s.Relative]), "n-port without gain should give relative patterns");
    fprintf("PASS  n-port files without gain fall back to relative insertion loss\n");

    %% 5. The header's antenna offset is filled in
    app.setupSpacing = 1.2262;  app.offsetSpacing = 0.8062;
    h = buildMeasurementHeader(app, pm);
    row = find(strcmp(h(:, 1), 'Antenna Offset (m)'));
    assert(isequal(h{row, 2}, 0.8062), "header antenna offset should not be blank");
    fprintf("PASS  results header records the antenna offset\n");

    fprintf("=== all plot series checks passed ===\n");
end
