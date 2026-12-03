function captureAppScreenshots(outDir, varargin)
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    % DESCRIPTION:
    % Opens the ARES app, walks every UI tab in turn, and writes a PNG of each one so the interface images in the
    % documentation can be refreshed without taking screenshots by hand. Intended to support the ReadTheDocs
    % workflow alongside extractDocs. Example usage:
    %
    %   - captureAppScreenshots()
    %   - captureAppScreenshots('./docs/readthedocs/source/assets/auto', 'Size', [1600 1000])
    %   - captureAppScreenshots([], 'LoadExamples', false)     % empty plots, as the app starts
    %
    % Before capturing, the example settings and data in data/ are loaded so the results tabs show filled plots:
    %
    %   - data/Settings/example_antenna_config.json        antenna measurement settings
    %   - data/PA/ZVE-3W-83+.csv                          PA results (CW and DC tabs)
    %   - data/PA/InputCableLinMag.s2p, OutputCableLinMag.s2p   PA calibration, "Small Signal" mode (CAL tab)
    %   - data/Antenna/3164-10 ... Horizontal Polarization.csv  reference antenna
    %   - data/Antenna/XW-24O-H10 Helical.csv             antenna results (2D radiation pattern tabs)
    %
    % Each capture is the whole app window, because exportapp works on figures and not on individual panels. Tabs
    % that live inside the PA or Antenna pages therefore appear alongside whatever panel is next to them.
    %
    % REQUIREMENTS:
    % Needs an interactive desktop session. exportapp captures a rendered on-screen window, so this will not work
    % under a headless session and is deliberately kept out of the default build tasks. Needs R2020b or newer.
    %
    % Tabs that are missing from the running app are skipped with a warning rather than failing the whole run, so
    % this keeps working when the UI gains or loses a tab.
    %
    % TODO:
    %   - The MOD, 3D radiation pattern and multi-port tabs still show empty plots: data/ has no modulated PA
    %     file, no antenna file with more than one phi cut, and no n-port antenna file. Add one of each to data/
    %     and load it in loadExamples_ below.
    %
    % INPUT:
    %   outDir    - (Optional) Folder to write the PNGs into. Defaults to a staging folder under the docs assets
    %               so that curated screenshots are never overwritten without review.
    %   Size      - (Optional) [width height] in pixels for the app window, pinned before capture so images stay
    %               consistent between runs. Defaults to [1280 800].
    %   SettleSec - (Optional) Seconds to wait after selecting a tab before capturing. Defaults to 0.75.
    %   LoadExamples - (Optional) Load the example settings and data first. Defaults to true.
    %
    % OUTPUT:
    %   None   (PNG files are written to outDir).
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

    if nargin < 1 || isempty(outDir)
        outDir = fullfile(pwd, 'docs', 'readthedocs', 'source', 'assets', 'auto');
    end

    ip = inputParser;
    ip.addParameter('Size',      [1280 800], @(v) isnumeric(v) && numel(v) == 2);
    ip.addParameter('SettleSec', 0.75,       @(v) isnumeric(v) && isscalar(v));
    ip.addParameter('LoadExamples', true,    @(v) islogical(v) || isnumeric(v));
    ip.parse(varargin{:});
    figSize   = ip.Results.Size;
    settleSec = ip.Results.SettleSec;
    loadExamples = logical(ip.Results.LoadExamples);

    if isempty(which('exportapp'))
        error('captureAppScreenshots:NoExportApp', ...
            'exportapp is required to capture uifigure windows (R2020b or newer).');
    end

    if ~exist(outDir, 'dir')
        mkdir(outDir);
    end

    % Output name, top-level tab, inner tab group, inner tab.
    % An empty group means the top-level tab is the whole view.
    views = {
        'info',              'InfoTab',           '',                ''
        'pa_instruments',    'PowerAmplifierTab', 'PASettingsPanel', 'PAInstrumentsTab'
        'pa_power_supply',   'PowerAmplifierTab', 'PASettingsPanel', 'PowerSupplyTab'
        'pa_stimulus',       'PowerAmplifierTab', 'PASettingsPanel', 'StimulusTab'
        'pa_signal_analysis','PowerAmplifierTab', 'PASettingsPanel', 'SignalAnalysisTab'
        'pa_calibration',    'PowerAmplifierTab', 'PASettingsPanel', 'CalibrationTab'
        'pa_safety',         'PowerAmplifierTab', 'PASettingsPanel', 'SafetyTab'
        'pa_plot',           'PowerAmplifierTab', 'PASettingsPanel', 'PAPlotTab'
        'pa_results_cw',     'PowerAmplifierTab', 'PAResultsTabs',   'CWTab'
        'pa_results_mod',    'PowerAmplifierTab', 'PAResultsTabs',   'MODTab'
        'pa_results_dc',     'PowerAmplifierTab', 'PAResultsTabs',   'DCTab'
        'pa_results_cal',    'PowerAmplifierTab', 'PAResultsTabs',   'CALTab'
        'ant_instruments',   'AntennaTab',        'AntennaSettings', 'AntInstrumentsTab'
        'ant_vna',           'AntennaTab',        'AntennaSettings', 'VNATab'
        'ant_tower',         'AntennaTab',        'AntennaSettings', 'TowerTab'
        'ant_linear_slider', 'AntennaTab',        'AntennaSettings', 'LinearSliderTab'
        'ant_plot',          'AntennaTab',        'AntennaSettings', 'AntennaPlotTab'
        'ant_reference',     'AntennaTab',        'AntennaPattern',  'ReferenceAntennaTab'
        'ant_pattern_2d',    'AntennaTab',        'AntennaPattern',  'RadiationPatternTab'
        'ant_pattern_3d',    'AntennaTab',        'AntennaPattern',  'RadiationPattern3DTab'
        'ant_nport',         'AntennaTab',        'AntennaPattern',  'NPortResultsTab'
        'settings_ui',       'SettingsTab',       'TabGroup',        'UITab'
        'settings_config',   'SettingsTab',       'TabGroup',        'LoadSaveConfigurationsTab'
        };

    app = ARES;
    closeApp = onCleanup(@() delete(app));   % close even if a capture throws
    drawnow;
    pause(2 * settleSec);   % let startupFcn finish before touching anything

    app.UIFigure.Position(3:4) = figSize;
    drawnow;

    if loadExamples
        loadExamples_(app);
        drawnow;
        pause(settleSec);
    end

    captured = 0;
    for k = 1:size(views, 1)
        name     = views{k, 1};
        topTab   = views{k, 2};
        groupName = views{k, 3};
        innerTab = views{k, 4};

        if ~selectTab(app, 'MainTabs', topTab)
            continue;
        end
        if ~isempty(groupName) && ~selectTab(app, groupName, innerTab)
            continue;
        end

        drawnow;
        pause(settleSec);

        outFile = fullfile(outDir, [name '.png']);
        try
            exportapp(app.UIFigure, outFile);
            fprintf('  captured %s\n', outFile);
            captured = captured + 1;
        catch ME
            warning('captureAppScreenshots:ExportFailed', ...
                'Could not capture %s: %s', name, ME.message);
        end
    end

    fprintf('Captured %d of %d views to: %s\n', captured, size(views, 1), outDir);
end

function loadExamples_(app)
    % Load the example settings and data from data/ so the results tabs have
    % filled plots. Uses the same app methods the load buttons call, so this
    % also exercises the real load path. A missing file is skipped with a
    % warning rather than failing the whole run.
    repoRoot = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
    dataDir  = fullfile(repoRoot, 'data');

    config = fullfile(dataDir, 'Settings', 'example_antenna_config.json');
    if haveFile_(config), app.loadConfigFile(config); end

    pa = fullfile(dataDir, 'PA', 'ZVE-3W-83+.csv');
    if haveFile_(pa), app.loadPADataFile(pa); end

    % The calibration files are used in "Small Signal" mode.
    calIn  = fullfile(dataDir, 'PA', 'InputCableLinMag.s2p');
    calOut = fullfile(dataDir, 'PA', 'OutputCableLinMag.s2p');
    if haveFile_(calIn) && haveFile_(calOut)
        app.CalibrationModeDropDown.Value = 'Small Signal';
        app.PAChangeCalibrationMode([]);
        app.loadSmallSignalFile('Input', calIn);
        app.loadSmallSignalFile('Output', calOut);
    end

    reference = fullfile(dataDir, 'Antenna', '3164-10 Open Boundary Quad-Ridged Horn Horizontal Polarization.csv');
    if haveFile_(reference), app.loadReferenceGainDataFile(reference); end

    antenna = fullfile(dataDir, 'Antenna', 'XW-24O-H10 Helical.csv');
    if haveFile_(antenna), app.loadAntennaDataFile(antenna); end

    fprintf('Loaded example settings and data from: %s\n', dataDir);
end

function ok = haveFile_(file)
    ok = isfile(file);
    if ~ok
        warning('captureAppScreenshots:NoExampleFile', 'Example file not found, skipping: %s', file);
    end
end

function ok = selectTab(app, groupName, tabName)
    % Select tabName within groupName, reporting rather than throwing when the
    % app no longer has either one.
    ok = false;
    if ~isprop(app, groupName)
        warning('captureAppScreenshots:NoTabGroup', ...
            'Tab group "%s" not found in the app; skipping.', groupName);
        return;
    end
    if ~isprop(app, tabName)
        warning('captureAppScreenshots:NoTab', ...
            'Tab "%s" not found in the app; skipping.', tabName);
        return;
    end
    app.(groupName).SelectedTab = app.(tabName);
    ok = true;
end
