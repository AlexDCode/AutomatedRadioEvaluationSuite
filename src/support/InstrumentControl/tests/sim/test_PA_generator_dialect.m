function test_PA_generator_dialect()
    %% test_PA_generator_dialect  —  PA generator migration equivalence checks
    %
    % The PA sweep used to drive app.SignalGenerator with 15 hardcoded
    % writeline() calls in Rohde & Schwarz SMW200A dialect. Those are now
    % driver method calls, so CommandSets/<Model>.json governs the wire format
    % and a non-SMW generator (e.g. the Keysight M9411A VXT) works at all.
    %
    % This test is the safety net for that migration. It asserts:
    %
    %   1. For the SMW200A the driver emits BYTE-IDENTICAL SCPI to the strings
    %      the measurement code used to build inline. The legacy format strings
    %      are reproduced verbatim below and sprintf'd the same way the old
    %      code did, so this compares against the real thing rather than
    %      against a hand-copied guess.
    %   2. The two intentional deltas are exactly the two documented ones and
    %      nothing else has crept in.
    %   3. The same driver calls produce valid VXT SCPI for the M9411A.
    %
    % NO hardware. Run with:  test_PA_generator_dialect
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    fprintf("=== PA generator migration equivalence ===\n");

    % Representative values taken from a real sweep.
    power = 12.5; freq = 3.5e9; modType = "QAM16"; srate = 5;

    %% 1. SMW200A: per-call byte equivalence with the pre-migration SCPI
    [sg, t] = makeGen_("SMW200A");

    % --- measureCW.m:24 / measureModulated.m:37 ---
    t.clearLog(); sg.setPower(power);
    assertSame_(t.CommandLog, ...
        sprintf(':SOURce1:POWer:LEVel:IMMediate:AMPLitude %g', power), "setPower");

    % --- runPAMeasurement.m:186 ---
    t.clearLog(); sg.setFrequencyCW(freq);
    assertSame_(t.CommandLog, ...
        sprintf(':SOURce1:FREQuency:CW %d', freq), "setFrequencyCW");

    % --- runPAMeasurement.m:240 ---
    t.clearLog(); sg.setOutputState(true);
    assertSame_(t.CommandLog, sprintf(':OUTPut1:STATe %d', 1), "setOutputState(true)");

    % --- runPAMeasurement.m:357 ---
    t.clearLog(); sg.setOutputState(false);
    assertSame_(t.CommandLog, sprintf(':OUTPut1:STATe %d', 0), "setOutputState(false)");

    % --- runPAMeasurement.m:94 ---
    t.clearLog(); sg.setModulationState(false);
    assertSame_(t.CommandLog, sprintf(':OUTPut:MODulation:STATe %d', 0), "setModulationState");

    fprintf("PASS  SMW200A: 5 single-command call sites are byte-identical\n");

    %% 2. SMW200A: safeShutdown reproduces the old two-line shutdown
    t.clearLog(); sg.safeShutdown();
    assertSame_(t.CommandLog, ...
        [string(sprintf(':SOURce1:POWer:LEVel:IMMediate:AMPLitude %d', -135))
         string(sprintf(':OUTPut1:STATe %d', 0))], "safeShutdown");
    fprintf("PASS  SMW200A: safeShutdown == old lines 440-441 verbatim\n");

    %% 3. SMW200A: ARB bring-up, with exactly one added command
    t.clearLog(); sg.configureDigitalModulation(modType, srate);

    legacy = [string(sprintf(':SOURce1:RADio:DMODulation:ARB:MODulation:TYPE %s', modType))
              string(sprintf(':SOURce:RADio:DMODulation:ARB:SRATe %d MSPS', srate))
              string(sprintf(':SOURce1:RADio:DMODulation:ARB:STATe %d', 1))
              "*OPC?"                                                    % was waitForInstrument
              string(sprintf(':OUTPut:MODulation:STATe %d', 1))];

    % DELTA 1 (intentional): the driver turns modulation off before
    % configuring. The old modulated branch did not, though the CW branch did.
    expected = [string(sprintf(':OUTPut:MODulation:STATe %d', 0)); legacy];
    assertSame_(t.CommandLog, expected, "configureDigitalModulation");

    % Pin the delta: dropping the added command must leave the legacy sequence
    % untouched, so this test fails loudly if a second command ever appears.
    assert(isequal(t.CommandLog(2:end), legacy), ...
        "more than the one documented delta was added to the ARB sequence");
    fprintf("PASS  SMW200A: ARB bring-up == legacy + exactly one leading MOD OFF\n");

    sg.disconnect();

    %% 4. E4433B: its 4-command JSON still drives the CW path unchanged
    [sg4, t4] = makeGen_("E4433B");
    t4.clearLog();
    sg4.setPower(power); sg4.setFrequencyCW(freq); sg4.safeShutdown();
    assertSame_(t4.CommandLog, ...
        [string(sprintf(':SOURce1:POWer:LEVel:IMMediate:AMPLitude %g', power))
         string(sprintf(':SOURce1:FREQuency:CW %d', freq))
         string(sprintf(':SOURce1:POWer:LEVel:IMMediate:AMPLitude %d', -135))
         string(sprintf(':OUTPut1:STATe %d', 0))], "E4433B CW path");
    fprintf("PASS  E4433B: CW + shutdown path unchanged\n");
    sg4.disconnect();

    %% 5. M9411A: the same call sequence now produces valid VXT SCPI
    % This is the whole point of the migration — identical MATLAB, different
    % wire format, chosen by the dialect file rather than by the caller.
    [sgv, tv] = makeGen_("M9411A");
    tv.clearLog();
    sgv.setPower(power);
    sgv.setFrequencyCW(freq);
    sgv.setOutputState(true);
    sgv.safeShutdown();
    assertSame_(tv.CommandLog, ...
        [":SOURce:POWer:LEVel:IMMediate:AMPLitude 12.5"
         ":SOURce:FREQuency:CW 3500000000"
         ":OUTPut:STATe 1"
         ":SOURce:POWer:LEVel:IMMediate:AMPLitude -135"
         ":OUTPut:STATe 0"], "M9411A CW path");

    % The safety-critical claim, stated as an assertion: nothing the PA sweep
    % sends to shut the VXT down carries an SMW-only node.
    tv.clearLog(); sgv.safeShutdown();
    shutdown = strjoin(tv.CommandLog, " ");
    for bad = ["SOURce1", "OUTPut1"]
        assert(~contains(shutdown, bad), ...
            "VXT shutdown still emits SMW-only node '%s'", bad);
    end
    fprintf("PASS  M9411A: same calls emit VXT SCPI; shutdown is SMW-free\n");
    sgv.disconnect();

    fprintf("=== all PA generator dialect checks passed ===\n");
end

function [sg, t] = makeGen_(model)
    t  = SimTransport("IdnString", "SIM," + model + ",SIM,1.0");
    sg = SignalGeneratorInstCtrl("auto", model, "SIM", "Transport", t);
    sg.connect();
end

function assertSame_(actual, expected, label)
    % string() first, THEN reshape: string(char) must collapse to one scalar
    % string, not split into one element per character.
    actual   = reshape(string(actual), [], 1);
    expected = reshape(string(expected), [], 1);
    assert(isequal(actual, expected), ...
        "%s SCPI mismatch:\n  expected: %s\n  actual:   %s", ...
        label, strjoin(expected, " | "), strjoin(actual, " | "));
end
