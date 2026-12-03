function test_PSU_slider_dialect()
    %% test_PSU_slider_dialect  —  PSU and slider migration equivalence checks
    %
    % Covers the last two subsystems that drove hardware with raw SCPI:
    %   - PSU: setPSUChannels.m, enablePSUChannels.m, and the DC read loops in
    %     measureCW.m / measureModulated.m
    %   - Slider: setLinearSlider.m and homeLinearSlider.m, which each opened
    %     their own tcpclient and reimplemented EmCenterSlider's logic
    %
    % Legacy format strings are reproduced verbatim and sprintf'd as the
    % deleted code did. NO hardware.
    %
    % Run with:  test_PSU_slider_dialect

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    fprintf("=== PSU + slider migration equivalence ===\n");

    %% 1. Channel designator parsing — the one place 'CH1'/'@1,2' is decoded
    assert(PSUInstCtrl.channelNumber('CH1')  == 1, "CH1 -> 1");
    assert(PSUInstCtrl.channelNumber('CH2')  == 2, "CH2 -> 2");
    assert(PSUInstCtrl.channelNumber('@1')   == 1, "@1 -> 1");
    assert(isequal(PSUInstCtrl.channelNumber('@1,2'), [1 2]), "@1,2 -> [1 2]");
    assert(PSUInstCtrl.channelNumber(2)      == 2, "numeric passthrough");
    fprintf("PASS  channelNumber decodes CH<n>, @<n>, @<n>,<m> and numerics\n");

    %% 2. apply() == setPSUChannels.m's :APPLy line
    [psu, t] = makePSU_();
    t.clearLog();
    psu.apply(PSUInstCtrl.channelNumber('CH1'), 28, 2);
    assertSame_(t.CommandLog, ...
        string(sprintf(':APPLy %s,%s,%s', 'CH1', num2str(28), num2str(2))), "apply");
    fprintf("PASS  apply() == legacy :APPLy for integer setpoints\n");

    %% 3. num2str vs %g across realistic bias values
    % setPSUChannels used num2str (5 significant digits); the driver formats
    % with %g (6). They agree on every voltage/current ARES actually sets;
    % where they differ, %g is the more precise of the two.
    vals = [0 0.001 0.01 0.1 0.5 1 2 2.5 3.3 5 12 24 28 28.5 48 1.25 15.75];
    for v = vals
        assert(strcmp(num2str(v), sprintf('%g', v)), ...
            "num2str/%%g disagree at %.12g — check the :APPLy formatting", v);
    end
    fprintf("PASS  num2str == %%g for all %d realistic bias setpoints\n", numel(vals));

    %% 4. setOutputState() == enablePSUChannels.m's :OUTPut:STATe line
    for spec = ["@1", "@2", "@1,2"]
        for state = [0 1]
            t.clearLog();
            psu.setOutputState(PSUInstCtrl.channelNumber(spec), state);
            assertSame_(t.CommandLog, ...
                string(sprintf(':OUTPut:STATe %d,(%s)', state, spec)), ...
                "setOutputState " + spec);
        end
    end
    fprintf("PASS  setOutputState() == legacy :OUTPut:STATe for @1/@2/@1,2 x on/off\n");

    %% 5. DC read loop == measureCW.m / measureModulated.m
    t.clearLog();
    ch = PSUInstCtrl.channelNumber('CH1');
    psu.measureVoltage(ch);
    psu.measureCurrent(ch);
    assertSame_(t.CommandLog, [ ...
        string(sprintf(':MEASure:SCALar:VOLTage:DC? %s', 'CH1'))
        string(sprintf(':MEASure:SCALar:CURRent:DC? %s', 'CH1'))], "DC reads");
    fprintf("PASS  measureVoltage/measureCurrent == legacy :MEASure:SCALar reads\n");
    psu.disconnect();

    %% 6. Slider: moveTo() == setLinearSlider.m's command sequence
    ts = sliderTransport_(0);          % start at 0 cm, arrive stationary
    slider = EmCenterSlider("sim", 1206, 1, ...
        "PositionTolerance_cm", 0.1, "Transport", ts);
    ts.clearLog();
    slider.setSpeedPreset(4);
    slider.moveTo(150);

    log = string(ts.CommandLog);
    assert(any(log == "AXIS1:S4"), "speed preset command missing");
    assert(any(log == "AXIS1:SK 150"), "move command missing (expected AXIS1:SK 150)");
    assert(any(log == "AXIS1:LL?") && any(log == "AXIS1:UL?"), "limit query missing");
    assert(any(log == "AXIS1:CP?"), "position query missing");
    assert(any(log == "AXIS1:DIR?"), "motion poll missing");
    assert(~any(contains(log, "ZERO")), "ZERO must never be sent during a move");
    fprintf("PASS  moveTo() emits S<n>/limits/CP?/SK/DIR? like setLinearSlider.m\n");

    %% 7. Slider: home() == homeLinearSlider.m, and never sends ZERO mid-home
    ts.clearLog();
    slider.home();
    log = string(ts.CommandLog);
    assert(any(log == "AXIS1:HOME"), "HOME command missing");
    assert(sum(log == "AXIS1:ERR?") >= 2, "expected fault checks before AND after homing");
    assert(any(log == "AXIS1:*OPC?"), "OPC poll missing");
    assert(~any(contains(log, "ZERO")), ...
        "ZERO mid-home corrupts the position reference — it must not be sent");
    % The wait loop must poll *OPC? and nothing else.
    firstOpc = find(log == "AXIS1:*OPC?", 1);
    lastOpc  = find(log == "AXIS1:*OPC?", 1, 'last');
    between  = log(firstOpc:lastOpc);
    assert(all(between == "AXIS1:*OPC?"), ...
        "the home wait loop sent something other than *OPC?: %s", strjoin(unique(between), ", "));
    fprintf("PASS  home() fault-checks both sides and polls *OPC? only\n");
    delete(slider);

    fprintf("=== all PSU + slider dialect checks passed ===\n");
end

function [psu, t] = makePSU_()
    t = SimTransport("IdnString", "SIM,E36233A,SIM,1.0");
    psu = PSUInstCtrl("auto", "E36233A", "SIM", "Transport", t);
    psu.connect();
end

function t = sliderTransport_(startPos_cm)
    % Slider sim: 0-200 cm rail, always reports stationary and fault-free, so
    % moveTo/home run to completion on the first poll.
    t = SimTransport("IdnString", "ETS-Lindgren,EMSlider,SIM,1.0");
    t.setResponse("AXIS1:LL?",   "0");
    t.setResponse("AXIS1:UL?",   "200");
    t.setResponse("AXIS1:CP?",   sprintf("%g", startPos_cm));
    t.setResponse("AXIS1:DIR?",  "0");     % 0 = stationary
    t.setResponse("AXIS1:ERR?",  "0");     % no fault
    t.setResponse("AXIS1:*OPC?", "1");     % operation complete
end

function assertSame_(actual, expected, label)
    actual   = reshape(string(actual), [], 1);
    expected = reshape(string(expected), [], 1);
    assert(isequal(actual, expected), ...
        "%s SCPI mismatch:\n  expected: %s\n  actual:   %s", ...
        label, strjoin(expected, " | "), strjoin(actual, " | "));
end
