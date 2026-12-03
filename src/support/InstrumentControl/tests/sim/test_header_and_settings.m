function test_header_and_settings()
    %% test_header_and_settings  —  file header, sweep rules, turntable range
    %
    % Checks the results-file metadata header (buildMeasurementHeader ->
    % measurementFileCell -> readMeasurementHeader / readMeasurementTable /
    % nportReadWide), the shared sweep/smoothing rules (start = end and
    % 1-point sweeps), and the turntable ThetaRange conversion. NO hardware.
    % Run with:  test_header_and_settings
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    addpath(genpath(fullfile(here, '..', '..', '..')));   % .../support/*
    w = warning('off', 'MATLAB:table:ModifiedAndSavedVarnames');
    restoreWarn = onCleanup(@() warning(w));

    fprintf("=== header + settings checks ===\n");

    %% 1. Sweep / smoothing rules
    ok = @(s, e, n, sm) AntennaMeasurementConfig.checkSweep(s, e, n, sm);
    assert(ok(1500, 1500, 1, 1),   "start = end with 1 point should be valid");
    assert(ok(1500, 1500, 11, 1),  "start = end with many points (zero span) should be valid");
    assert(ok(1500, 1500, 1, 5),   "1-point sweep ignores smoothing (it is turned off)");
    assert(~ok(2000, 1000, 11, 1), "end < start should fail");
    assert(~ok(1000, 2000, 0, 1),  "0 sweep points should fail");
    assert(~ok(1000, [], 11, 1),   "blank end frequency should fail");
    assert(ok(1000, 2000, 201, 41) && ~ok(1000, 2000, 201, 101), "25% smoothing rule");
    assert(ok(1000, 2000, 3, 1),   "smoothing 1 means off, so it passes any point count");
    assert(~AntennaMeasurementConfig.smoothingOn(5, 1) && AntennaMeasurementConfig.smoothingOn(5, 201) ...
        && ~AntennaMeasurementConfig.smoothingOn(1, 201), "smoothingOn");
    cfg = validConfig_();
    cfg.StartFrequency = 1500;  cfg.EndFrequency = 1500;  cfg.SweepPoints = 1;
    assert(cfg.validate(), "a saved single-frequency config should load as valid");
    fprintf("PASS  start = end and 1-point sweeps allowed; smoothing rules kept\n");

    %% 2. Turntable range
    c = @AntennaPositioner.thetaCommandAngle;
    assert(isequal(c([-90 0 90 180], "-180to180"), [-90 0 90 180]), "-180to180 sends angles as-is");
    assert(isequal(c([-90 0 90 180], "0to360"), [270 0 90 180]), "0to360 sends mod 360");
    m = @AntennaPositioner.thetaMeasurementAngle;
    assert(isequal(m([270 0 90 180], "0to360"), [-90 0 90 180]), "readback converts back");

    P = createAntennaParametersTable(-180:90:180, 0);
    assert(isequal(P.("Theta (deg)")', [-90 0 90 180]), "-180to180 order should be ascending theta");
    P = createAntennaParametersTable(-180:90:180, 0, "0to360");
    assert(isequal(P.("Theta (deg)")', [0 90 180 -90]), "0to360 order should follow the turntable");

    simT = SimTransport();
    em = SCPIInstrument("auto", "EMCenter", "SIM", "Transport", simT);
    em.connect();
    pos = AntennaPositioner(em);
    pos.ThetaRange = "0to360";
    pos.moveTheta(-90);
    assert(any(simT.CommandLog == "1A:SK 270"), "0to360 positioner should send SK 270 for -90");
    pos.ThetaRange = "-180to180";
    pos.moveTheta(-90);
    seeks = simT.CommandLog(startsWith(simT.CommandLog, "1A:SK"));
    assert(seeks(end) == "1A:SK -90", "-180to180 positioner should send SK -90");
    em.disconnect();

    cfg = validConfig_();
    cfg.ThetaRange = "0to360";
    tmp = [tempname '.json'];
    c1 = onCleanup(@() delete(tmp));
    cfg.saveToJSON(tmp);
    assert(AntennaMeasurementConfig.loadFromJSON(tmp).ThetaRange == "0to360", "config JSON lost ThetaRange");
    fprintf("PASS  ThetaRange: command conversion, sort order, positioner, config JSON\n");

    %% 3. Header round trip on an n-port file
    pm = PortMap(4);
    pm.setPort(1, "Transmitter", "AUT");
    pm.setPort(2, "Receiver", "Reference", "C:\cal, vivaldi\V.csv", "Gain (dBi)");
    pm.setPort(3, "Receiver", "Reference", "C:\cal\H.csv", "Absolute Gain (dBi)");

    app = fakeApp_();
    header = buildMeasurementHeader(app, pm);

    fv = [1e9; 2e9];
    S = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for nm = pm.sparamsNeeded()
        S(char(nm)) = 0.2 * ones(2, 1);
    end
    q = computeNPortQuantities(fv, S, pm, 1.0, containers.Map('KeyType', 'double', 'ValueType', 'any'));
    T = appendNPortRows(createNPortResultsTable(), 0, 0, q);

    nfile = [tempname '.csv'];
    c2 = onCleanup(@() delete(nfile));
    [C, asCell] = measurementFileCell(T, header);
    assert(asCell, "n-port data is always written as cells");
    writecell(C, nfile);

    [meta, k] = readMeasurementHeader(nfile);
    assert(k == size(header, 1) + 1, "DATA line should come right after the header");
    assert(abs(meta.AntennaSpacingm - 1.231) < 1e-12 && abs(meta.AntennaOffsetm - 0.8062) < 1e-12, ...
        "spacing / offset not read back");
    assert(meta.TurntableRange == "0to360" && meta.SweepPoints == 2, "settings not read back");
    rp = meta.PortMap;
    assert(isequal(rp.transmitPorts(), 1) && isequal(rp.receivePorts(), [2 3]) ...
        && isequal(rp.referencePorts(), [2 3]), "port map not read back");
    [gf, gc] = rp.gainSourceAtPort(2);
    assert(gf == "C:\cal, vivaldi\V.csv" && gc == "Gain (dBi)", "gain file with a comma not read back");
    [~, gc3] = rp.gainSourceAtPort(3);
    assert(gc3 == "Absolute Gain (dBi)", "per-port gain column not read back");
    assert(isNPortWideFile(nfile), "headered n-port file should still be detected");
    L = nportReadWide(nfile);
    assert(height(L) == height(T), "n-port rows changed through the headered file");
    fprintf("PASS  n-port header: settings, port map + per-port gain files round trip\n");

    %% 4. Header on a legacy single-header table (also read as a reference file)
    legacy = table([0; 0], [0; 0], [1000; 2000], [5; 6], [-20; -21], ...
        'VariableNames', {'Theta (deg)', 'Phi (deg)', 'Frequency (MHz)', 'Gain (dBi)', 'Return Loss (dB)'});
    lfile = [tempname '.csv'];
    c3 = onCleanup(@() delete(lfile));
    writecell(measurementFileCell(legacy, buildMeasurementHeader(app, PortMap.legacyTwoPort())), lfile);
    [Lt, lmeta] = readMeasurementTable(lfile);
    assert(height(Lt) == 2 && isequal(Lt{:, end}, [-20; -21]), "legacy data not read after header");
    assert(lmeta.PortMap.isLegacyTwoPort(), "legacy port map should read back as legacy");
    assert(~isNPortWideFile(lfile), "headered legacy file is not n-port");
    [rf, rg] = readReferenceGainFile(lfile, "Gain (dBi)");
    assert(isequal(rf, [1e9; 2e9]) && isequal(rg, [5; 6]), "reference gain read through a header");
    fprintf("PASS  legacy header: table + reference gain read past the DATA line\n");

    %% 5. Files with no header load exactly as before
    pfile = [tempname '.csv'];
    c4 = onCleanup(@() delete(pfile));
    writetable(legacy, pfile);
    [~, k0] = readMeasurementHeader(pfile);
    P0 = readMeasurementTable(pfile);
    assert(k0 == 0 && isequal(P0, readtable(pfile, 'Delimiter', ',')), "no-header read should be unchanged");
    [Cn, asCelln] = measurementFileCell(legacy, {});
    assert(~asCelln && isempty(Cn), "no header + plain table keeps the writetable path");
    fprintf("PASS  files without a header read exactly as before\n");

    %% 6. Per-port gain columns in the port table
    R = pm.toPortRows();
    assert(all(ismember({'GainFile', 'GainColumn'}, R.Properties.VariableNames)), "table lacks gain columns");
    R.GainFile(1) = "ignored.csv";  R.GainColumn(1) = "Gain (dBi)";   % AUT row: dropped
    back = PortMap.fromUITable(R);
    [g1, ~] = back.gainSourceAtPort(1);
    [g2, ~] = back.gainSourceAtPort(2);
    assert(g1 == "" && g2 == "C:\cal, vivaldi\V.csv", "gain files per reference port only");
    fprintf("PASS  port table carries a gain file per reference port\n");

    fprintf("=== all header + settings checks passed ===\n");
end

function app = fakeApp_()
    % Just the fields buildMeasurementHeader reads.
    app.setupSpacing = 1.231;
    app.offsetSpacing = 0.8062;
    app.LinearSliderCurrentPosition.Value = 12;
    app.ThetaRangeDropDown.Value = '0 to 360';
    app.VNAStartFrequency.Value = 1000;
    app.VNAEndFrequency.Value = 2000;
    app.VNASweepPoints.Value = 2;
    app.SmoothingPoints.Value = 1;
end

function cfg = validConfig_()
    cfg = AntennaMeasurementConfig();
    cfg.StartFrequency  = 1000;  cfg.EndFrequency = 2000;
    cfg.SweepPoints     = 201;   cfg.SmoothingPoints = 1;
    cfg.AntennaSize     = 0.1;
    cfg.TableStartAngle = 0; cfg.TableStepAngle = 5; cfg.TableEndAngle = 90;
    cfg.TowerStartAngle = 0; cfg.PhiMode = "Single";
end
