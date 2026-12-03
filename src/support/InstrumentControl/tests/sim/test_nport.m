function test_nport()
    %% test_nport  —  headless checks for the n-port measurement pipeline
    %
    % Track A of n-port VNA support (Transmitter/Receiver model): the VNA
    % complex-by-name read, the reference-gain reader, the gain/reciprocity/
    % efficiency computations, the long-format results table, and the save/load
    % schema detection. NO hardware. Run with:  test_nport
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    addpath(genpath(fullfile(here, '..', '..', '..')));   % .../support/*

    fprintf("=== n-port pipeline checks ===\n");

    % Port map used throughout: Tx=1, Rx=2, Rx=3 (reference horn).
    refCsv = [tempname '.csv'];
    cleaner0 = onCleanup(@() delete(refCsv));
    refT = table([0;0;0], [0;0;0], [1000;1500;2000], [5;6;7], [10;11;12], ...
        'VariableNames', {'Theta (deg)', 'Phi (deg)', 'Frequency (MHz)', ...
                          'Gain (dBi)', 'Absolute Gain (dBi)'});
    writetable(refT, refCsv);

    pm = PortMap(4);
    pm.setPort(1, "Transmitter", "AUT");
    pm.setPort(2, "Receiver",    "AUT");
    pm.setPort(3, "Receiver",    "Reference", refCsv, "Gain (dBi)");
    names = pm.sparamsNeeded();     % S11,S12,S13,S21,S22,S31,S33

    %% 1. VNAInstCtrl.measureComplexByName on a simulated 4-port VNA
    npts    = 11;
    freqVec = linspace(1e9, 2e9, npts);

    simT = SimTransport("IdnString", "Keysight,N5232B,SIM,1.0");
    catEntries = strings(1, numel(names));
    for ci = 1:numel(names)
        catEntries(ci) = "CH1_" + names(ci) + "," + names(ci);
    end
    simT.setResponse("CALC1:PAR:CAT:EXT?", char(strjoin(catEntries, ",")));
    simT.BinaryFcn = @(cmd, ~) simBinary_(cmd, simT, npts, freqVec, "CH1_" + names);

    vna = VNAInstCtrl("Keysight", "N5232B", "SIM", "Transport", simT);
    vna.connect();
    [f, S] = vna.measureComplexByName(names);
    assert(numel(f) == npts, "freq length wrong");
    assert(S.Count == numel(names), "wrong number of S-parameters read");
    posOfS21 = find(names == "S21");            % value encodes catalog order
    s21 = S('S21');
    assert(abs(real(s21(1)) - posOfS21) < 1e-9, "trace selection/read mismatch");
    assert(~any(contains(simT.CommandLog, "DEF:EXT")), ...
        "no traces should be created when all are already configured");
    vna.disconnect();
    fprintf("PASS  measureComplexByName reads named complex traces (sim 4-port)\n");

    %% 1b. Keysight auto-create: only the app's legacy S11/S21/S22 layout exists
    % (with a gap in measurement numbers), ARES adds the rest by name.
    legacy = ["Meas1" "S11"; "Phase1" "S11"; "Meas3" "S22"; "Phase3" "S22"; "Meas2" "S21"];
    kT = SimTransport("IdnString", "Keysight,N5232B,SIM,1.0");
    kT.ResponseFcn = @(cmd) keysightResponse_(cmd, kT, legacy);
    kT.BinaryFcn   = @(cmd, ~) simBinary_(cmd, kT, npts, freqVec, ...
                         @() keysightNames_(kT, legacy));
    kvna = VNAInstCtrl("Keysight", "N5232B", "SIM", "Transport", kT);
    kvna.connect();
    [~, kS] = kvna.measureComplexByName(names);
    created = kT.CommandLog(contains(kT.CommandLog, "DEF:EXT"));
    assert(numel(created) == 4, "should create exactly S12,S13,S31,S33");
    assert(all(contains(created, "'ARES_")), "created traces should be named ARES_Sij");
    fed = kT.CommandLog(contains(kT.CommandLog, "FEED"));
    assert(isequal(fed(1), "DISP:WIND3:TRAC1:FEED 'ARES_S12'") && ...
           isequal(fed(end), "DISP:WIND3:TRAC4:FEED 'ARES_S33'"), "traces fed to window 3 in order");
    measNames = keysightNames_(kT, legacy);
    v = kS('S21');
    assert(abs(real(v(1)) - find(measNames == "Meas2")) < 1e-9, "legacy S21 read by name");
    v = kS('S33');
    assert(abs(real(v(1)) - find(measNames == "ARES_S33")) < 1e-9, "created S33 read by name");
    % A second call finds everything and creates nothing more.
    kvna.ensureTraces(names);
    assert(sum(contains(kT.CommandLog, "DEF:EXT")) == 4, "second ensureTraces should be a no-op");
    kvna.disconnect();
    fprintf("PASS  Keysight auto-creates missing traces and selects by name\n");

    %% 2. readReferenceGainFile (ARES CSV + column selection)
    [~, ~, cols] = readReferenceGainFile(refCsv);
    assert(numel(cols) == 2, "should offer 2 gain columns");
    [rf, rg] = readReferenceGainFile(refCsv, "Gain (dBi)");
    assert(isequal(rf, [1e9; 1.5e9; 2e9]) && isequal(rg, [5; 6; 7]), ...
        "wrong reference gain column extracted");
    fprintf("PASS  readReferenceGainFile lists + selects a gain column\n");

    %% 3. Compute functions with known values
    n3 = 3;  fv = [1e9 1.5e9 2e9]';
    Sm = containers.Map("KeyType", "char", "ValueType", "any");
    Sm('S11') = 0.10 * ones(n3,1);
    Sm('S22') = 0.15 * ones(n3,1);
    Sm('S33') = 0.20 * ones(n3,1);
    Sm('S21') = 0.20 * ones(n3,1);
    Sm('S12') = 0.10 * ones(n3,1);
    Sm('S31') = 0.50 * exp(1i*deg2rad(170)) * ones(n3,1);
    Sm('S13') = 0.30 * exp(1i*deg2rad(-170)) * ones(n3,1);

    refGains = containers.Map('KeyType','double','ValueType','any');
    refGains(3) = struct('freqHz', fv, 'gaindBi', [5;5;5]);
    spacing = 1.0;

    % Efficiency (Tx=1, AUT ports {1,2}): eta = 1-|S11|^2-|S21|^2 = 0.95
    eff = calculateRadiationEfficiency(fv, Sm, pm);
    assert(numel(eff) == 1 && eff.TxPort == 1, "one AUT transmitter expected");
    assert(abs(eff.EfficiencyLinear(1) - 0.95) < 1e-9, "efficiency value wrong");
    fprintf("PASS  calculateRadiationEfficiency (1-sum over AUT ports)\n");

    % Reciprocity: S31 vs S13 -> mag delta = 20log10(0.5/0.3); phase 170-(-170) -> -20
    rec = calculateReciprocity(fv, Sm, pm);
    r13 = rec(arrayfun(@(x) x.PortA==1 && x.PortB==3, rec));
    assert(abs(r13.MagDeltadB(1)    - 20*log10(0.5/0.3)) < 1e-9, "recip mag delta wrong");
    assert(abs(r13.PhaseDeltadeg(1) - (-20))            < 1e-9, "recip phase wrap wrong");
    fprintf("PASS  calculateReciprocity (mag delta + phase wrap)\n");

    % Gain: only the AUT<->Reference crossing (Tx1->Rx3, S31) is a gain path;
    % Tx1->Rx2 (AUT->AUT through) is NOT. Matches measureAntennaGain on |S31|.
    g = computePathGains(fv, Sm, pm, spacing, refGains);
    assert(numel(g) == 1 && g.SParam == "S31", "only S31 should be a gain path");
    assert(g.RefPort == 3 && g.AUTPort == 1, "reference/AUT ends misidentified");
    expect = measureAntennaGain(fv, 20*log10(0.5*ones(n3,1)), spacing, [5;5;5], fv);
    assert(max(abs(g.GaindBi - expect(:))) < 1e-9, "reference-path gain wrong");
    % Reference with no gain data -> gain path skipped (no error).
    gNoRef = computePathGains(fv, Sm, pm, spacing, containers.Map('KeyType','double','ValueType','any'));
    assert(isempty(gNoRef), "gain should skip when the reference has no gain data");
    fprintf("PASS  computePathGains: gain only on crossings, skips w/o ref data\n");

    %% 4. Long-format table assembly + save/load schema detection
    q = computeNPortQuantities(fv, Sm, pm, spacing, refGains);
    T = appendNPortRows(createNPortResultsTable(), 0, 0, q);
    quants = unique(T.Quantity);
    for want = ["Gain (dBi)" "Insertion Loss (dB)" "Return Loss (dB)" ...
                "Radiation Efficiency" "Reciprocity Mag Delta (dB)"]
        assert(any(quants == want), "missing quantity: " + want);
    end
    fprintf("PASS  appendNPortRows builds the long/tidy table (%d rows)\n", height(T));

    tmp = [tempname '.csv'];
    cleaner2 = onCleanup(@() delete(tmp));
    writetable(T, tmp);
    T2 = readtable(tmp, 'Delimiter', ',');
    T2.Properties.VariableNames = regexprep(T2.Properties.VariableNames, '_', '');
    fakeApp.Antenna_Data = [];
    processAntennaData(fakeApp, T2);            % must NOT throw (n-port branch)
    assert(all(ismember({'Quantity','Value'}, T2.Properties.VariableNames)), ...
        "n-port columns lost through save/load");
    threw = false;
    try
        processAntennaData(fakeApp, table((1:3)', 'VariableNames', {'Something'}));
    catch
        threw = true;
    end
    assert(threw, "legacy schema check should still reject a non-antenna table");
    fprintf("PASS  processAntennaData detects n-port format, still guards legacy\n");

    %% 4b. Two-header wide format round trip (compact save layout <-> long)
    Cw = nportLongToWide(T);
    assert(size(Cw,1) == numel(unique(T.("Frequency (MHz)"))) + 2, ...
        "wide should have one row per (theta,phi,freq) + 2 header rows");
    wtmp = [tempname '.csv'];
    cleaner3 = onCleanup(@() delete(wtmp));
    writecell(Cw, wtmp);
    assert(isNPortWideFile(wtmp), "two-header wide file should be detected");
    assert(~isNPortWideFile(tmp), "the long single-header file should NOT be detected as wide");
    Lw = nportReadWide(wtmp);
    assert(any(strcmp(string(Lw.Quantity),'Gain (dBi)')) && ...
           any(strcmp(string(Lw.Quantity),'Radiation Efficiency')), "quantities lost in wide round trip");
    m1 = strcmp(string(T.("S-Parameter")),'S31') & strcmp(string(T.Quantity),'Gain (dBi)');
    m2 = strcmp(string(Lw.SParameter),'S31') & strcmp(string(Lw.Quantity),'Gain (dBi)');
    assert(abs(T.Value(find(m1,1)) - Lw.Value(find(m2,1))) < 1e-9, "value changed in wide round trip");
    assert(~isempty(nportToWideAntenna(Lw, "S31")), "melted-long should still feed the plot pivot");
    fprintf("PASS  two-header wide format round-trips (long<->wide)\n");

    %% 5. Plot-series selection (drives plotNPortAntenna)
    gainSeries = selectNPortSeries(T, "Gain (dBi)");
    assert(numel(gainSeries) == 1 && gainSeries(1).Label == "S31", "expected 1 gain series (S31)");
    ilSeries = selectNPortSeries(T, "Insertion Loss (dB)");
    assert(numel(ilSeries) == 2, "expected 2 insertion-loss series (S21, S31)");
    effSeries = selectNPortSeries(T, "Radiation Efficiency");
    assert(numel(effSeries) == 1 && effSeries(1).Label == "Port 1", ...
        "efficiency series should be per transmitter");
    assert(~isempty(selectNPortSeries(T2, "Gain (dBi)")), "selection failed on reloaded table");
    fprintf("PASS  selectNPortSeries splits quantities into per-path lines\n");

    %% 5b. Pivot to legacy wide shape (feeds the 2D/3D radiation plots)
    W = nportToWideAntenna(T);          % default gain path = S31
    assert(all(ismember({'Thetadeg','Phideg','FrequencyMHz','GaindBi', ...
        'AbsoluteGaindBi','ReturnLossdB'}, W.Properties.VariableNames)), ...
        "pivot missing legacy wide columns");
    assert(height(W) == n3, "pivot row count should equal the gain path's samples");
    assert(all(~isnan(W.ReturnLossdB)), "pivot should join the driven port's return loss");
    assert(isempty(nportToWideAntenna(T, "S99")), "pivot of a missing path is empty");
    fprintf("PASS  nportToWideAntenna pivots a gain path to legacy wide format\n");

    %% 6. Dispatch flag
    assert(PortMap.legacyTwoPort().isLegacyTwoPort(), "legacy map should dispatch to legacy path");
    assert(~pm.isLegacyTwoPort(), "4-port map should dispatch to n-port path");
    fprintf("PASS  isLegacyTwoPort routes legacy vs n-port correctly\n");

    %% 7. Copper Mountain dialect: enumerate traces via CALC1:PARk:DEF?
    cmtT = SimTransport("IdnString", "Copper Mountain,CMT808U,SIM,1.0");
    cmtT.ResponseFcn = @(cmd) cmtResponse_(cmd, names);
    cmtT.BinaryFcn   = @(cmd, ~) cmtBinary_(cmd, cmtT, npts, freqVec);
    cvna = VNAInstCtrl("auto", "CMT808U", "SIM", "Transport", cmtT);
    cvna.connect();
    assert(cvna.hasCommand('trace_param?'), "CMT dialect should register trace_param?");
    [cf, cS] = cvna.measureComplexByName(names);   % uses the per-trace DEF? path
    assert(numel(cf) == npts && cS.Count == numel(names), "CMT read wrong shape");
    kS31 = find(names == "S31");
    v = cS('S31');
    assert(abs(real(v(1)) - kS31) < 1e-9, "CMT trace selection/read mismatch");
    cvna.disconnect();
    fprintf("PASS  Copper Mountain dialect enumerates + reads named traces\n");

    %% 7b. Copper Mountain auto-create: grow the channel, then rebuild when full
    gT = SimTransport("IdnString", "Copper Mountain,CMT808U,SIM,1.0");
    gT.ResponseFcn = @(cmd) cmtStatefulResponse_(cmd, gT, ["S11" "S21"]);
    gT.BinaryFcn   = @(cmd, ~) cmtBinary_(cmd, gT, npts, freqVec);
    gvna = VNAInstCtrl("auto", "CMT808U", "SIM", "Transport", gT);
    gvna.connect();
    [~, gS] = gvna.measureComplexByName(names);
    params = cmtParams_(gT.CommandLog, ["S11" "S21"]);
    assert(numel(params) == 7 && all(ismember(names, params)), "channel should hold all 7 traces");
    assert(params(1) == "S11" && params(2) == "S21", "existing traces should be kept");
    assert(any(gT.CommandLog == "CALC1:PAR:COUN 7"), "trace count should grow 2 -> 7");
    v = gS('S33');
    assert(abs(real(v(1)) - find(params == "S33")) < 1e-9, "created S33 read from its trace");
    gvna.disconnect();

    fullCh = ["S11" repmat("S44", 1, 13)];        % 14 used, 6 more won't fit in 16
    fT = SimTransport("IdnString", "Copper Mountain,CMT808U,SIM,1.0");
    fT.ResponseFcn = @(cmd) cmtStatefulResponse_(cmd, fT, fullCh);
    fvna = VNAInstCtrl("auto", "CMT808U", "SIM", "Transport", fT);
    fvna.connect();
    fvna.ensureTraces(names);
    assert(isequal(cmtParams_(fT.CommandLog, fullCh), names(:)'), ...
        "full channel should be rebuilt with exactly the needed traces");
    fvna.disconnect();
    fprintf("PASS  Copper Mountain auto-creates traces (grow, rebuild when full)\n");

    fprintf("=== all n-port pipeline checks passed ===\n");
end

function catl = keysightCatalog_(log, initial)
    % Simulated PNA catalog: the initial [name param] rows plus one row per
    % CALC1:PAR:DEF:EXT 'name','param' written so far.
    catl = initial;
    for line = log(:)'
        tok = regexp(char(line), "^CALC1:PAR:DEF:EXT '([^']+)','([^']+)'$", 'tokens', 'once');
        if ~isempty(tok), catl(end+1, :) = string(tok); end %#ok<AGROW>
    end
end

function n = keysightNames_(simT, initial)
    catl = keysightCatalog_(simT.CommandLog, initial);
    n = catl(:, 1);
end

function s = keysightResponse_(cmd, simT, initial)
    s = "";
    if contains(upper(string(cmd)), "PAR:CAT:EXT?")
        catl = keysightCatalog_(simT.CommandLog, initial);
        s = """" + strjoin(reshape(catl', 1, []), ",") + """";
    end
end

function p = cmtParams_(log, initial)
    % Simulated Copper Mountain channel: trace parameters after replaying the
    % CALC1:PAR:COUN n / CALC1:PARk:DEF Sij writes. New traces default to S11.
    p = initial(:)';
    for line = log(:)'
        c = regexp(char(line), '^CALC1:PAR:COUN (\d+)$', 'tokens', 'once');
        if ~isempty(c)
            n = str2double(c{1});
            p = [p(1:min(n, numel(p))), repmat("S11", 1, max(0, n - numel(p)))];
            continue;
        end
        d = regexp(char(line), '^CALC1:PAR(\d+):DEF (S\d\d)$', 'tokens', 'once');
        if ~isempty(d), p(str2double(d{1})) = string(d{2}); end
    end
end

function s = cmtStatefulResponse_(cmd, simT, initial)
    p = cmtParams_(simT.CommandLog, initial);
    s = "";
    u = upper(string(cmd));
    if u == "CALC1:PAR:COUN?"
        s = string(numel(p));
    else
        tok = regexp(char(u), '^CALC1:PAR(\d+):DEF\?$', 'tokens', 'once');
        if ~isempty(tok)
            k = str2double(tok{1});
            if k >= 1 && k <= numel(p), s = p(k); end
        end
    end
end

function s = cmtResponse_(cmd, names)
    % Simulated Copper Mountain: trace count + per-trace parameter (CALC1:PARk:DEF?).
    s = "";
    u = upper(string(cmd));
    if contains(u, "PAR:COUN")
        s = string(numel(names));
    else
        tok = regexp(char(u), 'CALC1:PAR(\d+):DEF\?', 'tokens', 'once');
        if ~isempty(tok)
            k = str2double(tok{1});
            if k >= 1 && k <= numel(names), s = names(k); end
        end
    end
end

function d = cmtBinary_(cmd, simT, npts, freqVec)
    % CMT frequency axis (SENS1:FREQ:DATA?) or complex SDATA for the selected
    % trace (CALC1:PARk:SEL), value encoding the trace index.
    if contains(upper(string(cmd)), "FREQ:DATA")
        d = freqVec;
        return;
    end
    log = simT.CommandLog;
    sel = log(contains(log, ":SEL"));
    k = 1;
    if ~isempty(sel)
        tok = regexp(char(sel(end)), 'CALC1:PAR(\d+):SEL', 'tokens', 'once');
        if ~isempty(tok), k = str2double(tok{1}); end
    end
    c = k * (1 + 0.5i) * ones(1, npts);
    d = zeros(1, 2*npts);
    d(1:2:end) = real(c);
    d(2:2:end) = imag(c);
end

function d = simBinary_(cmd, simT, npts, freqVec, measNames)
    % Simulated binary responder: frequency axis, or complex SDATA whose value
    % encodes the catalog position of the most-recently-selected measurement
    % (CALC1:PAR:SEL 'name') so trace selection is verifiable.
    if contains(upper(string(cmd)), "VAL")
        d = freqVec;
        return;
    end
    if isa(measNames, 'function_handle'), measNames = measNames(); end
    log = simT.CommandLog;
    sel = log(startsWith(log, "CALC1:PAR:SEL"));
    k = 1;
    if ~isempty(sel)
        tok = regexp(char(sel(end)), "'([^']+)'", 'tokens', 'once');
        k = find(measNames == string(tok{1}), 1);
    end
    c = k * (1 + 0.5i) * ones(1, npts);
    d = zeros(1, 2*npts);
    d(1:2:end) = real(c);
    d(2:2:end) = imag(c);
end
