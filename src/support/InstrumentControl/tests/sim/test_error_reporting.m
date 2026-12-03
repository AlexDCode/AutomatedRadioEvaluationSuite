function test_error_reporting()
    %% test_error_reporting  —  checks for SCPIInstrument error-queue reporting
    %
    % SCPI instruments do not object out loud: a command they cannot parse is
    % dropped and a note is filed in a queue nobody reads. ARES had a
    % checkError() method that was never called from anywhere, so every
    % measurement could complete with settings that were silently never
    % applied — the failure mode that hurts most when someone adds a new
    % instrument with an imperfect dialect.
    %
    % The two properties that matter, and that this test pins:
    %
    %   1. SILENT ON A HEALTHY INSTRUMENT. If this ever warns on a working
    %      SMW200A / N9000B / E36233A it will be turned off, and then it
    %      protects nobody. Checks 1-3.
    %   2. LOUD, SPECIFIC AND NON-FATAL ON A REJECTION. Names the instrument,
    %      lists every queued entry, and does NOT throw — an instrument with a
    %      stale queue entry must not start failing runs that work today.
    %      Checks 4-7.
    %
    % NO hardware. Run with:  test_error_reporting

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    fprintf("=== error-queue reporting checks ===\n");

    %% 1. Clean instrument: no warning, ok == true, empty summary
    [inst, t] = makeInst_();                    % SimTransport answers +0,"No error"
    [ok, summary, warns] = reportCapturing_(inst, "bring-up");
    assert(ok, "a clean instrument must report ok");
    assert(summary == "", "a clean instrument must report an empty summary");
    assert(isempty(warns), "a clean instrument must not warn (got: %s)", strjoin(warns, " | "));
    fprintf("PASS  clean instrument: silent, ok = true\n");

    %% 2. Clean instrument costs exactly one query
    t.clearLog();
    inst.reportErrors("bring-up");
    assert(isequal(string(t.CommandLog), "SYST:ERR?"), ...
        "expected exactly one SYST:ERR? on a clean queue, got: %s", ...
        strjoin(string(t.CommandLog), " | "));
    fprintf("PASS  clean instrument costs exactly one SYST:ERR?\n");

    %% 3. clearErrors sends *CLS and nothing else
    t.clearLog();
    inst.clearErrors();
    assert(isequal(string(t.CommandLog), "*CLS"), ...
        "clearErrors should send *CLS, got: %s", strjoin(string(t.CommandLog), " | "));
    fprintf("PASS  clearErrors() == *CLS\n");
    inst.disconnect();

    %% 4. One queued error: warns once, names it, stays non-fatal
    [inst, t] = makeInst_();
    queueErrors_(t, {'-113,"Undefined header"'});
    [ok, summary, warns] = reportCapturing_(inst, "analyzer setup");

    assert(~ok, "a rejected command must report ok = false");
    assert(contains(summary, "Undefined header"), "summary should carry the message");
    assert(isscalar(warns), "expected exactly one warning, got %d", numel(warns));
    assert(contains(warns(1), "-113"),            "warning should carry the code");
    assert(contains(warns(1), "analyzer setup"),  "warning should carry the context");
    assert(contains(warns(1), "CommandSets"),     "warning should point at the dialect file");
    fprintf("PASS  single rejection: one warning, with code, context and next step\n");
    inst.disconnect();

    %% 5. The queue is FIFO and can hold several — drain all of them
    % checkError() reads one entry. Reporting only the first would hide the
    % rest, which is how you fix one dialect typo and think you are done.
    [inst, t] = makeInst_();
    queueErrors_(t, {'-113,"Undefined header"', ...
                     '-222,"Data out of range"', ...
                     '-109,"Missing parameter"'});
    [ok, summary, warns] = reportCapturing_(inst, "bring-up");
    assert(~ok, "ok must be false");
    for expected = ["-113", "-222", "-109"]
        assert(contains(summary, expected), "summary lost error %s", expected);
    end
    assert(isscalar(warns), "all queued errors belong in ONE warning, got %d", numel(warns));
    assert(contains(warns(1), "3 command(s)"), "warning should state how many were rejected");
    fprintf("PASS  drains the whole FIFO queue into a single warning\n");
    inst.disconnect();

    %% 6. A queue that never empties is capped, not spun on
    [inst, t] = makeInst_();
    t.ResponseFcn = @(cmd) alwaysFailing_(cmd);
    [ok, ~, ~] = reportCapturing_(inst, "wedged instrument");
    assert(~ok, "a permanently faulting instrument should report not-ok");
    nq = sum(string(t.CommandLog) == "SYST:ERR?");
    assert(nq > 0 && nq <= 20, ...
        "drain must be capped at MaxErrorDrain (20), issued %d queries", nq);
    fprintf("PASS  wedged instrument: drain capped at %d queries, no hang\n", nq);
    inst.disconnect();

    %% 7. An instrument with no usable error queue is treated as clean
    % Reporting a failure here would break working rigs whose SYST:ERR? is
    % unsupported or times out — the check must never be the thing that
    % stops a measurement.
    [inst, t] = makeInst_();
    t.ResponseFcn = @(cmd) errorOnQuery_(cmd);
    [ok, summary, warns] = reportCapturing_(inst, "no queue");
    assert(ok, "an unreadable error queue must be reported as clean, not failed");
    assert(summary == "" && isempty(warns), "must stay silent when it cannot tell");
    fprintf("PASS  unreadable error queue: silent, treated as clean\n");
    inst.disconnect();

    %% 8. Real drivers inherit it and stay silent through a full setup
    % The regression that matters for the existing bench: driving the actual
    % configuration sequences must produce no warnings at all.
    ta = SimTransport("IdnString", "SIM,N9000B,SIM,1.0");
    sa = SignalAnalyzerInstCtrl("auto", "N9000B", "SIM", "Transport", ta);
    sa.connect();
    warns = runCapturing_(@() analyzerSetup_(sa));
    assert(isempty(warns), "healthy analyzer setup warned: %s", strjoin(warns, " | "));

    tg = SimTransport("IdnString", "SIM,SMW200A,SIM,1.0");
    sg = SignalGeneratorInstCtrl("auto", "SMW200A", "SIM", "Transport", tg);
    sg.connect();
    warns = runCapturing_(@() generatorSetup_(sg));
    assert(isempty(warns), "healthy generator setup warned: %s", strjoin(warns, " | "));

    tp = SimTransport("IdnString", "SIM,E36233A,SIM,1.0");
    psu = PSUInstCtrl("auto", "E36233A", "SIM", "Transport", tp);
    psu.connect();
    warns = runCapturing_(@() psuSetup_(psu));
    assert(isempty(warns), "healthy PSU setup warned: %s", strjoin(warns, " | "));

    fprintf("PASS  analyzer + generator + PSU setups stay silent when healthy\n");
    sa.disconnect(); sg.disconnect(); psu.disconnect();

    fprintf("=== all error-reporting checks passed ===\n");
end

%% --- exercised sequences -------------------------------------------------

function analyzerSetup_(sa)
    sa.clearErrors();
    sa.scpi('rst');
    sa.setSweepPoints(1001);
    sa.setSpan(10e6);
    sa.setReferenceLevel(30);
    sa.setTraceFormat('REAL', 64);
    sa.setByteOrder('SWAPped');
    sa.reportErrors("signal analyzer setup");
end

function generatorSetup_(sg)
    sg.clearErrors();
    sg.configureDigitalModulation("QAM16", 5);
    sg.reportErrors("signal generator setup");
end

function psuSetup_(psu)
    psu.clearErrors();
    psu.apply(1, 28, 2);
    psu.setOutputState([1 2], true);
    psu.reportErrors("PSU A output enable");
end

%% --- helpers -------------------------------------------------------------

function [inst, t] = makeInst_()
    t = SimTransport("IdnString", "SIM,TESTBOX,SIM,1.0");
    inst = SCPIInstrument("auto", "auto", "SIM", "Transport", t);
    inst.connect();
    t.clearLog();
end

function queueErrors_(t, entries)
    % Serve `entries` from SYST:ERR? one at a time, then report the queue
    % empty — the FIFO behaviour of a real instrument.
    remaining = entries;
    t.ResponseFcn = @responder;
    function s = responder(cmd)
        if ~contains(upper(string(cmd)), "ERR?")
            s = "";                      % fall through to the built-in heuristics
            return;
        end
        if isempty(remaining)
            s = '+0,"No error"';
        else
            s = remaining{1};
            remaining(1) = [];
        end
    end
end

function s = alwaysFailing_(cmd)
    if contains(upper(string(cmd)), "ERR?")
        s = '-113,"Undefined header"';   % never drains
    else
        s = "";
    end
end

function s = errorOnQuery_(cmd)
    if contains(upper(string(cmd)), "ERR?")
        error("SimTransport:Timeout", "no error queue on this instrument");
    end
    s = "";
end

function [ok, summary, warns] = reportCapturing_(inst, context) %#ok<STOUT,INUSD>
    % Call reportErrors, capturing any warning it raises.
    %
    % The warning must stay ENABLED to be captured — a warning switched off
    % with warning('off', id) is never issued and never reaches lastwarn.
    % evalc keeps the console clean instead.
    %
    % Code Analyzer cannot see through the evalc string, so it believes
    % inst/context are unused and ok/summary are never set. They are, inside
    % the eval. Hence the suppressions on the signature.
    lastwarn('');
    txt = evalc('[ok, summary] = inst.reportErrors(context);'); %#ok<NASGU>
    warns = lastWarnAsString_();
end

function warns = runCapturing_(fcn) %#ok<INUSD>
    % Run a void function, capturing any warning it raises.
    % (fcn is used inside the evalc string — see reportCapturing_ above.)
    lastwarn('');
    txt = evalc('fcn();');   %#ok<NASGU>
    warns = lastWarnAsString_();
end

function w = lastWarnAsString_()
    m = lastwarn();
    if isempty(m), w = strings(0, 1); else, w = string(m); end
end
