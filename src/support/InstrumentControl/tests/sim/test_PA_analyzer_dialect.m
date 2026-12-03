function test_PA_analyzer_dialect()
    %% test_PA_analyzer_dialect  —  PA analyzer migration equivalence checks
    %
    % Companion to test_PA_generator_dialect.m, for the ~104 raw analyzer
    % writeline/writeread/readbinblock calls that measureCW.m,
    % measureModulated.m and runPAMeasurement.m used to make directly.
    %
    % Every legacy format string is reproduced verbatim below and sprintf'd
    % exactly as the deleted code did, so this compares the driver against the
    % real thing rather than a hand-copied guess.
    %
    % NO hardware. Run with:  test_PA_analyzer_dialect

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    fprintf("=== PA analyzer migration equivalence ===\n");

    % Values representative of a real sweep. Reference level is an INTEGER,
    % which is what ARES uses in practice and what makes the %d -> %g change
    % byte-neutral; the fractional case is checked separately at the end.
    npts = 1001; span = 10e6; ref = 30; fc = 3.5e9; chBW = 5e6; offs = 10e6;

    [sa, t] = makeSA_("N9000B", fc, span, npts);

    %% 1. Sweep / display bring-up (was runPAMeasurement.m:49-54)
    t.clearLog();
    sa.scpi('rst');
    sa.setSweepPoints(npts);
    sa.setSpan(span);
    sa.setReferenceLevel(ref);
    sa.setTraceFormat('REAL', 64);
    sa.setByteOrder('SWAPped');

    assertSame_(t.CommandLog, [ ...
        "*RST"
        string(sprintf(':SENSe:SWEep:POINts %d', npts))
        string(sprintf(':SENSe:FREQuency:SPAN %g', span))
        string(sprintf(':DISPlay:WINDow:TRACe:Y:SCALe:RLEVel %g', ref))
        string(sprintf(':FORMat:TRACe:DATA %s,%d', 'REAL', 64))
        string(sprintf(':FORMat:BORDer %s', 'SWAPped'))], "analyzer bring-up");
    fprintf("PASS  bring-up (*RST, points, span, ref level, format, byte order)\n");

    %% 2. Modulated extras (was runPAMeasurement.m:57-64)
    t.clearLog();
    sa.setOBWSpan(span);
    sa.configureAveraging(true, 100);
    sa.setTraceMode(2, 'MAXHold');

    assertSame_(t.CommandLog, [ ...
        string(sprintf(':SENSe:OBWidth:FREQuency:SPAN %g', span))
        string(sprintf(':SENSe:AVERage:STATe %d', 1))
        string(sprintf(':SENSe:AVERage:COUNt %d', 100))
        string(sprintf(':TRACe%d:MODE %s', 2, 'MAXHold'))], "modulated extras");
    fprintf("PASS  modulated extras (OBW span, averaging, max-hold trace)\n");

    %% 3. Per-point centre frequency + continuous restore
    t.clearLog();
    sa.setCenterFrequency(fc);
    sa.setContinuous(true);
    assertSame_(t.CommandLog, [ ...
        string(sprintf(':SENSe:FREQuency:CENTer %g', fc))
        string(sprintf(':INITiate:CONTinuous %d', 1))], "per-point");
    fprintf("PASS  centre frequency + continuous-trigger restore\n");

    %% 4. measurePowerAt reproduces measureCW.m's whole acquisition
    t.clearLog();
    p = sa.measurePowerAt(fc);

    assertSame_(t.CommandLog, [ ...
        string(sprintf(':INITiate:CONTinuous %d', 0))
        ":INITiate:IMMediate"
        "*WAI"
        "*OPC?"                                     % was waitForInstrument
        ":FREQ:RF:CENT?"
        ":FREQ:SPAN?"
        ":SWE:POIN?"
        string(sprintf(':TRACe:DATA? %s', 'TRACe1'))
        "*CLS"], "measurePowerAt");
    assert(abs(p - -12.34) < 1e-9, "measurePowerAt returned %g, expected -12.34", p);
    fprintf("PASS  measurePowerAt == measureCW.m's 9-command sequence\n");

    %% 5. Occupied Bandwidth (was measureModulated.m:45-53)
    t.clearLog();
    sa.selectOBW();
    sa.setReferenceLevel(ref, "obw");
    sa.scpi('wai');
    sa.readOBW();
    assertSame_(t.CommandLog, [ ...
        ":INITiate:OBWidth"
        string(sprintf(':DISPlay:OBWidth:VIEW:WINDow:TRACe:Y:SCALe:RLEVel %d', ref))
        "*WAI"
        ":READ:OBWidth?"], "OBW");
    fprintf("PASS  OBW select/ref-level/read\n");

    %% 6. Swept-SA spectrum trigger + dual trace fetch
    t.clearLog();
    sa.selectSweptSA();
    sa.setReferenceLevel(ref);
    sa.setContinuous(false);
    sa.scpi('init_imm');
    sa.getFrequencyAxis();
    sa.readTraceNamed('TRACe1');
    sa.readTraceNamed('TRACe2');

    assertSame_(t.CommandLog, [ ...
        ":INITiate:SANalyzer"
        string(sprintf(':DISPlay:WINDow:TRACe:Y:SCALe:RLEVel %d', ref))
        string(sprintf(':INITiate:CONTinuous %d', 0))
        ":INITiate:IMMediate"
        ":FREQ:RF:CENT?"
        ":FREQ:SPAN?"
        ":SWE:POIN?"
        string(sprintf(':TRACe:DATA? %s', 'TRACe1'))
        string(sprintf(':TRACe:DATA? %s', 'TRACe2'))], "spectrum");
    fprintf("PASS  Swept SA trigger + average/max-hold trace fetch\n");

    %% 7. ACP configuration and read (was measureModulated.m:215-220, 247)
    t.clearLog();
    sa.selectACP();
    sa.configureACP(chBW, span, ref, offs);
    sa.readACP();

    assertSame_(t.CommandLog, [ ...
        ":INITiate:ACP"
        string(sprintf(':SENSe:MCPower:CARRier:LIST:BANDwidth:INTegration %d', chBW))
        string(sprintf(':SENSe:ACPower:FREQuency:SPAN %d', span))
        string(sprintf(':DISPlay:ACPower:VIEW:WINDow:TRACe:Y:SCALe:RLEVel %d', ref))
        string(sprintf(':SENSe:ACPower:OFFSet:OUTer:LIST:BANDwidth:INTegration %d', chBW))
        string(sprintf(':SENSe:ACPower:OFFSet:OUTer:LIST:FREQuency %d', offs))
        ":READ:ACP?"], "ACP");
    fprintf("PASS  ACP select/configure/read in the legacy command order\n");

    sa.disconnect();

    %% 8. The one intentional delta: reference level %d -> %g
    % Integer reference levels (what ARES uses) are byte-identical, which is
    % what checks 5-7 above already prove by comparing against the %d strings.
    % For a FRACTIONAL level the legacy %d emitted scientific notation, which
    % is the latent bug this change fixes.
    assert(strcmp(sprintf('%d', 30), sprintf('%g', 30)), ...
        "integer reference levels must be byte-identical under %%d and %%g");
    legacyFrac = sprintf(':DISPlay:WINDow:TRACe:Y:SCALe:RLEVel %d', 10.5);
    newFrac    = sprintf(':DISPlay:WINDow:TRACe:Y:SCALe:RLEVel %g', 10.5);
    assert(contains(legacyFrac, "e+01"), ...
        "expected the legacy %%d form to mangle a fractional reference level");
    assert(endsWith(newFrac, "10.5"), "the %%g form should emit 10.5 plainly");
    fprintf("PASS  ref-level delta: identical for integers, fixes fractional\n");

    %% 9. An M9411A analyzer takes the same calls and re-dialects cleanly
    [vxt, tv] = makeSA_("M9411A", fc, span, npts);
    tv.clearLog();
    vxt.scpi('mode_sa');
    vxt.setSweepPoints(npts);
    vxt.measurePowerAt(fc);
    log = strjoin(tv.CommandLog, " ");
    assert(startsWith(log, ":INSTrument:SELect SA"), "VXT should accept mode selection");
    assert(contains(log, ":TRACe:DATA? TRACe1"), "VXT trace read missing");
    fprintf("PASS  M9411A analyzer drives the same API\n");
    vxt.disconnect();

    fprintf("=== all PA analyzer dialect checks passed ===\n");
end

function [sa, t] = makeSA_(model, fc, span, npts)
    t = SimTransport("IdnString", "SIM," + model + ",SIM,1.0");
    t.setResponse(":FREQ:RF:CENT?", sprintf("%.10g", fc));
    t.setResponse(":FREQ:SPAN?",    sprintf("%.10g", span));
    t.setResponse(":SWE:POIN?",     sprintf("%d", npts));
    trace = -80 * ones(1, npts);
    trace((npts + 1) / 2) = -12.34;          % carrier bin sits dead centre
    t.BinaryFcn = @(cmd, ~) trace;
    sa = SignalAnalyzerInstCtrl("auto", model, "SIM", "Transport", t);
    sa.connect();
end

function assertSame_(actual, expected, label)
    actual   = reshape(string(actual), [], 1);
    expected = reshape(string(expected), [], 1);
    assert(isequal(actual, expected), ...
        "%s SCPI mismatch:\n  expected: %s\n  actual:   %s", ...
        label, strjoin(expected, " | "), strjoin(actual, " | "));
end
