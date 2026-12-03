function test_M9411A()
    %% test_M9411A  —  headless checks for the Keysight M9411A VXT dialect
    %
    % The M9411A VXT PXIe Vector Transceiver is one box holding two ARES
    % instruments: an RF source (Generator) and an X-Series analyzer
    % (Analyzer). Both are driven through CommandSets/M9411A.json.
    %
    % The source half is where the dialect actually differs from the ARES
    % defaults: the VXT uses the X-Series internal-source subsystem
    % (:SOURce:..., no "1" suffix) and plays ARB waveform FILES — it has no
    % :SOURce1:RADio:DMODulation:ARB subsystem at all. Sending the SMW200A /
    % E4433B defaults to a VXT produces -113 "Undefined header" and leaves the
    % RF output in whatever state it was already in, so these checks assert the
    % exact bytes the drivers put on the wire. NO hardware.
    % Run with:  test_M9411A
    %
    % Prints PASS lines; throws on the first failed assertion.
    %
    % SCPI verified against:
    %   Keysight "X-Series Signal Analyzers Spectrum Analyzer Mode User's &
    %   Programmer's Reference" (9018-04666) and "IQ Analyzer Mode User's &
    %   Programmer's Reference" (9018-04709), both of which cover
    %   M9410A/M9411A/M9415A/M9416A alongside the N9000B.

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    fprintf("=== M9411A VXT dialect checks ===\n");

    %% 1. Source: CW bring-up emits the VXT :SOURce subsystem, not the SMW's
    t  = SimTransport("IdnString", "Keysight Technologies,M9411A,MY00000001,X.0");
    sg = SignalGeneratorInstCtrl("Keysight Technologies", "M9411A", "SIM", "Transport", t);
    sg.connect();
    t.clearLog();

    sg.setFrequencyCW(3.5e9);
    sg.setPower(-10);
    sg.setOutputState(true);

    expected = [":SOURce:FREQuency:CW 3500000000"
                ":SOURce:POWer:LEVel:IMMediate:AMPLitude -10"
                ":OUTPut:STATe 1"];
    assert(isequal(t.CommandLog, expected), ...
        "CW bring-up SCPI wrong:" + newline + strjoin(t.CommandLog, newline));
    fprintf("PASS  CW bring-up uses :SOURce/:OUTPut (no SOURce1/OUTPut1)\n");

    %% 2. Frequency keeps 1 Hz resolution across the M9411A's 1 MHz - 6 GHz range
    % The ARES default fmt is "%d", which sprintf silently renders as %e for a
    % non-integer double; "%g" would round to 6 significant digits (a 4 kHz
    % error at 5.8 GHz). The dialect uses %.10g, which is exact to 1 Hz at 6 GHz.
    t.clearLog();
    sg.setFrequencyCW(5812345678);
    assert(t.CommandLog(end) == ":SOURce:FREQuency:CW 5812345678", ...
        "frequency lost resolution: " + t.CommandLog(end));
    fprintf("PASS  set_freq_cw keeps 1 Hz resolution at 5.8 GHz\n");

    %% 3. Safe shutdown still means "minimum power AND RF off"
    t.clearLog();
    sg.safeShutdown();
    assert(isequal(t.CommandLog, ...
        [":SOURce:POWer:LEVel:IMMediate:AMPLitude -135"; ":OUTPut:STATe 0"]), ...
        "safeShutdown SCPI wrong:" + newline + strjoin(t.CommandLog, newline));
    fprintf("PASS  safeShutdown drives -135 dBm then RF off\n");

    %% 4. Modulated bring-up selects an ARB waveform file (VXT has no DMODulation)
    % ARES's ModulationType string is used as the waveform-segment name, and
    % the sample clock is set from the "symbol rate" field in MHz. Selecting a
    % waveform can trigger a load of unpredictable length, hence the ;*WAI.
    t.clearLog();
    sg.configureDigitalModulation("LTE20_QAM16", 122.88);

    expected = [":OUTPut:MODulation:STATe 0"
                ":SOURce:RADio:ARB:WAVeform ""LTE20_QAM16"";*WAI"
                ":SOURce:RADio:ARB:SCLock:RATE 122.88 MHz"
                ":SOURce:RADio:ARB:STATe 1"
                "*OPC?"
                ":OUTPut:MODulation:STATe 1"];
    assert(isequal(t.CommandLog, expected), ...
        "ARB bring-up SCPI wrong:" + newline + strjoin(t.CommandLog, newline));
    fprintf("PASS  configureDigitalModulation selects an ARB waveform + sample clock\n");

    %% 5. No SMW200A / E4433B mnemonic survives anywhere in the source dialect
    % Guards against a future edit to the driver defaults leaking through: any
    % of these on a VXT is an undefined header, not a no-op.
    all_ = strjoin(t.CommandLog, " ");
    for bad = ["SOURce1", "OUTPut1", "DMODulation", "MSPS"]
        assert(~contains(all_, bad), "SMW-only mnemonic '%s' reached the VXT", bad);
    end
    fprintf("PASS  no SOURce1/OUTPut1/DMODulation/MSPS leaks into VXT traffic\n");

    sg.disconnect();

    %% 6. Analyzer: X-Series SA-mode dialect, end to end through measurePowerAt
    fc = 3.5e9; span = 1e6; npts = 201;
    ta = SimTransport("IdnString", "Keysight Technologies,M9411A,MY00000001,X.0");
    ta.setResponse(":FREQ:RF:CENT?", sprintf("%.10g", fc));
    ta.setResponse(":FREQ:SPAN?",    sprintf("%.10g", span));
    ta.setResponse(":SWE:POIN?",     sprintf("%d", npts));
    trace = -80 * ones(1, npts);
    trace((npts + 1) / 2) = -12.34;          % carrier bin sits dead centre
    ta.BinaryFcn = @(cmd, ~) trace;

    sa = SignalAnalyzerInstCtrl("Keysight Technologies", "M9411A", "SIM", "Transport", ta);
    sa.connect();
    ta.clearLog();

    sa.setCenterFrequency(fc);
    sa.setSpan(span);
    p = sa.measurePowerAt(fc);

    assert(abs(p - -12.34) < 1e-9, "measurePowerAt returned %g, expected -12.34", p);
    expected = [":SENSe:FREQuency:CENTer 3500000000"
                ":SENSe:FREQuency:SPAN 1000000"
                ":INITiate:CONTinuous 0"
                ":INITiate:IMMediate"
                "*WAI"
                "*OPC?"
                ":FREQ:RF:CENT?"
                ":FREQ:SPAN?"
                ":SWE:POIN?"
                ":TRACe:DATA? TRACe1"
                "*CLS"];
    assert(isequal(ta.CommandLog, expected), ...
        "analyzer SCPI wrong:" + newline + strjoin(ta.CommandLog, newline));
    fprintf("PASS  measurePowerAt drives SA-mode SCPI and reads the carrier bin\n");

    %% 7. VXT-only extras are registered and reachable via scpi()
    ta.clearLog();
    sa.scpi('mode_sa');
    sa.scpi('input_port', 'RFIN');
    sa.scpi('trace_format');
    sa.scpi('byte_order');
    assert(isequal(ta.CommandLog, [":INSTrument:SELect SA"
                                   ":FEED:RF:PORT RFIN"
                                   ":FORMat:TRACe:DATA REAL,64"
                                   ":FORMat:BORDer SWAPped"]), ...
        "VXT extras SCPI wrong:" + newline + strjoin(ta.CommandLog, newline));
    fprintf("PASS  mode/port/format helpers emit VXT-valid SCPI\n");

    sa.disconnect();

    %% 8. The database rows build both halves, and the JSON really loaded
    csv = fullfile(here, '..', '..', '..', 'instrumentAddresses.csv');
    tbl = InstrumentFactory.readDatabase(csv);
    rows = tbl(contains(tbl.Description, "M9411A"), :);
    assert(height(rows) == 2, "expected 2 M9411A rows in the database, found %d", height(rows));
    assert(isequal(sort(rows.Type), ["Analyzer"; "Generator"]), ...
        "M9411A rows should cover Generator and Analyzer");
    assert(isscalar(unique(rows.Address)), "both M9411A roles must share one address");

    for k = 1:height(rows)
        inst = InstrumentFactory.createFromRow(rows(k,:), "Simulate", true);
        assert(inst.hasCommand('mode_sa'), ...
            "%s row did not load CommandSets/M9411A.json", rows.Type(k));
        assert(inst.hasCommand('arb_mod_type'), "arb_mod_type missing from dialect");
        delete(inst);
    end
    fprintf("PASS  InstrumentFactory builds both M9411A roles with the dialect loaded\n");

    fprintf("=== all M9411A checks passed ===\n");
end
