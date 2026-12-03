function test_app_save_load()
    %% test_app_save_load  —  settings and data save/load through the app
    %
    % Opens the real ARES window (no instruments needed) and checks:
    %   1. Settings: the example settings file loads into the UI, the UI
    %      saves back to JSON, and that file loads back to the same values.
    %   2. PA data: the sample PA file loads and fills the CW and DC plots;
    %      saving it and loading it back gives the same table.
    %   3. PA calibration: the sample input/output S-parameter files load
    %      and fill the CAL plots.
    %   4. Reference antenna: the sample reference file loads and fills the
    %      reference plots; saving it and loading it back gives the same data.
    %   5. Antenna data: the sample antenna file loads and fills the pattern
    %      plots, saving it the way a measurement does (with the setup
    %      header) and loading it back gives the same data, and the angle
    %      dropdowns start on the position closest to theta = 0, phi = 0.
    %
    % Any load that ends in an app error (ARES_Error_Log.txt grows) fails.
    % Needs a desktop session (it opens a window). Run with:
    %   test_app_save_load
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    repo = fullfile(here, '..', '..', '..', '..', '..');
    addpath(fullfile(repo, 'src'));
    addpath(genpath(fullfile(repo, 'src', 'support')));
    w = warning('off', 'MATLAB:table:ModifiedAndSavedVarnames');
    restoreWarn = onCleanup(@() warning(w));

    dataDir = fullfile(repo, 'data');
    files.config    = fullfile(dataDir, 'Settings', 'example_antenna_config.json');
    files.pa        = fullfile(dataDir, 'PA', 'ZVE-3W-83+.csv');
    files.calIn     = fullfile(dataDir, 'PA', 'InputCableLinMag.s2p');
    files.calOut    = fullfile(dataDir, 'PA', 'OutputCableLinMag.s2p');
    files.reference = fullfile(dataDir, 'Antenna', '3164-10 Open Boundary Quad-Ridged Horn Horizontal Polarization.csv');
    files.antenna   = fullfile(dataDir, 'Antenna', 'XW-24O-H10 Helical.csv');

    tmp = tempname;
    mkdir(tmp);
    removeTmp = onCleanup(@() rmdir(tmp, 's'));

    errorLog = fullfile(userpath, 'ARES', 'ARES_Error_Log.txt');

    fprintf("=== app save/load checks ===\n");
    app = ARES;
    closeApp = onCleanup(@() delete(app));
    drawnow;

    %% 1. Settings
    logSize = logSize_(errorLog);
    app.loadConfigFile(files.config);
    expected = AntennaMeasurementConfig.loadFromJSON(files.config);
    assertSameConfig_(AntennaMeasurementConfig.fromApp(app), expected, "example settings file");
    assert(contains(app.ConfigLoadStatusLabel.Text, "example_antenna_config.json"), "load status label not updated");

    app.VNAStartFrequency.Value = 1500;
    app.VNASweepPoints.Value = 101;
    app.TableStepAngle.Value = 5;
    saved = fullfile(tmp, 'settings.json');
    app.saveConfigFile(saved);
    assert(isfile(saved), "settings file was not written");
    assert(contains(app.ConfigSaveStatusLabel.Text, "settings.json"), "save status label not updated");
    savedCfg = AntennaMeasurementConfig.loadFromJSON(saved);
    assert(savedCfg.StartFrequency == 1500 && savedCfg.SweepPoints == 101 && savedCfg.TableStepAngle == 5, ...
        "saved settings do not hold the edited values");

    app.loadConfigFile(files.config);       % change everything back...
    app.loadConfigFile(saved);              % ...then load the saved file
    assertSameConfig_(AntennaMeasurementConfig.fromApp(app), savedCfg, "saved settings file");
    assertNoNewErrors_(errorLog, logSize, "settings save/load");
    fprintf("PASS  settings: example file loads, UI saves to JSON, saved file loads back\n");

    %% 2. PA data
    logSize = logSize_(errorLog);
    app.loadPADataFile(files.pa);
    assert(~isempty(app.PA_DataTable) && height(app.PA_DataTable) > 0, "PA data not loaded");
    assertPlotted_(app, ["SingleFrequencyPAPlot", "PeakGainPlot", "PeakDEPAEPlot", ...
        "PASupplyCurrentPlot", "PASupplyPowerPlot"], "PA");
    original = app.PA_DataTable;

    paSaved = fullfile(tmp, 'pa_saved.csv');
    saveData(readtable(files.pa, 'VariableNamingRule', 'preserve'), '', {}, paSaved);
    app.PA_DataTable = [];
    app.loadPADataFile(paSaved);
    assertSameTable_(app.PA_DataTable, original, "PA data after save and reload");
    assertNoNewErrors_(errorLog, logSize, "PA data save/load");
    fprintf("PASS  PA data: loads and plots, save + reload gives the same table\n");

    %% 3. PA calibration files
    logSize = logSize_(errorLog);
    % The load buttons are only enabled in a mode that uses the files.
    app.CalibrationModeDropDown.Value = 'Small Signal';
    app.PAChangeCalibrationMode([]);
    app.loadSmallSignalFile('Input', files.calIn);
    app.loadSmallSignalFile('Output', files.calOut);
    assert(strcmp(app.InputSpFile, files.calIn) && strcmp(app.OutputSpFile, files.calOut), ...
        "calibration file paths not stored");
    assert(strcmp(app.InputSmallSignalFilenameField.Value, 'InputCableLinMag.s2p'), "input file name not shown");
    assertPlotted_(app, ["InputCalibrationPlot", "OutputCalibrationPlot"], "PA calibration");
    assertNoNewErrors_(errorLog, logSize, "PA calibration load");
    fprintf("PASS  PA calibration: input and output S-parameter files load and plot\n");

    %% 4. Reference antenna
    logSize = logSize_(errorLog);
    app.loadReferenceGainDataFile(files.reference);
    assert(~isempty(app.ReferenceGainFile) && height(app.ReferenceGainFile) > 0, "reference not loaded");
    assert(strcmp(app.ReferenceGainFileField.Value, ...
        '3164-10 Open Boundary Quad-Ridged Horn Horizontal Polarization.csv'), "reference file name not shown");
    assertPlotted_(app, ["GainvsFrequencyBoresight", "ReturnLossBoresight"], "reference antenna");
    original = app.ReferenceGainFile;

    refSaved = fullfile(tmp, 'reference_saved.csv');
    saveData(readtable(files.reference, 'VariableNamingRule', 'preserve'), '', {}, refSaved);
    app.ReferenceGainFile = [];
    app.loadReferenceGainDataFile(refSaved);
    assertSameTable_(app.ReferenceGainFile, original, "reference data after save and reload");
    assertNoNewErrors_(errorLog, logSize, "reference save/load");
    fprintf("PASS  reference antenna: loads and plots, save + reload gives the same data\n");

    %% 5. Antenna data
    logSize = logSize_(errorLog);
    app.loadAntennaDataFile(files.antenna);
    assert(~isempty(app.Antenna_Data) && height(app.Antenna_Data) > 0, "antenna data not loaded");
    assert(string(app.ThetaDropDown.Value) == "0" && string(app.PhiDropDown.Value) == "0", ...
        "antenna file should open on theta = 0, phi = 0 (got theta " + string(app.ThetaDropDown.Value) + ...
        ", phi " + string(app.PhiDropDown.Value) + ")");
    assertPlotted_(app, ["GainvsFrequency2DPattern", "ReturnLoss2DPattern"], "antenna 2D pattern");
    original = app.Antenna_Data;

    % Save it the way runAntennaMeasurement does: setup header, then data.
    antSaved = fullfile(tmp, 'antenna_saved.csv');
    saveData(readtable(files.antenna, 'VariableNamingRule', 'preserve'), '', ...
        buildMeasurementHeader(app, PortMap.legacyTwoPort()), antSaved);
    app.Antenna_Data = [];
    app.loadAntennaDataFile(antSaved);
    assertSameTable_(app.Antenna_Data, original, "antenna data after save and reload");
    assertNoNewErrors_(errorLog, logSize, "antenna save/load");
    fprintf("PASS  antenna data: loads and plots, save (with setup header) + reload gives the same data\n");

    % Closest-to-zero start when 0 itself was not measured; 352 is 8 deg
    % from 0 on the circle, 7 is 7 deg away, so theta 7 should be picked.
    % For phi, 350 is closer to 0 than 90.
    [th, ph] = ndgrid([-170 7 352], [90 350]);
    n = numel(th);
    T = table(th(:), ph(:), repmat(2000, n, 1), zeros(n, 1), zeros(n, 1), zeros(n, 1), zeros(n, 1), ...
        'VariableNames', {'Theta (deg)', 'Phi (deg)', 'Frequency (MHz)', 'Gain (dBi)', ...
        'Return Loss (dB)', 'Return Loss (deg)', 'Absolute Gain (dBi)'});
    offZero = fullfile(tmp, 'antenna_off_zero.csv');
    saveData(T, '', {}, offZero);
    app.loadAntennaDataFile(offZero);
    assert(string(app.ThetaDropDown.Value) == "7" && string(app.PhiDropDown.Value) == "350", ...
        "expected theta 7, phi 350 (got theta " + string(app.ThetaDropDown.Value) + ", phi " + ...
        string(app.PhiDropDown.Value) + ")");
    fprintf("PASS  antenna dropdowns start on the measured angle closest to 0 (wrapping 352/350)\n");

    fprintf("=== all app save/load checks passed ===\n");
end

function n = logSize_(file)
    d = dir(file);
    if isempty(d), n = 0; else, n = d.bytes; end
end

function assertNoNewErrors_(file, before, what)
    after = logSize_(file);
    if after > before
        txt = fileread(file);
        error("test_app_save_load:AppError", "%s logged an app error:\n%s", what, txt(before+1:end));
    end
end

function assertPlotted_(app, axesNames, what)
    for name = axesNames
        ax = app.(name);
        assert(~isempty(ax.Children), what + ": plot " + name + " is empty");
    end
end

function assertSameTable_(a, b, what)
    assert(isequal(size(a), size(b)), what + ": size changed");
    assert(isequal(a.Properties.VariableNames, b.Properties.VariableNames), what + ": columns changed");
    for v = string(a.Properties.VariableNames)
        x = a.(v);  y = b.(v);
        if isnumeric(x)
            same = isequaln(x, y) || max(abs(x(:) - y(:)), [], 'omitnan') <= 1e-9 * max(1, max(abs(y(:)), [], 'omitnan'));
        else
            same = isequaln(x, y);
        end
        assert(same, what + ": column " + v + " changed");
    end
end

function assertSameConfig_(got, want, what)
    props = setdiff(string(properties(want)), "PortMapping");
    for p = props'
        a = got.(p);  b = want.(p);
        assert(isequaln(a, b), what + ": " + p + " is " + string(a) + ", expected " + string(b));
    end
end
