function test_N5247B()
    %% test_N5247B  —  checks for the Keysight PNA-X N5247B dialect
    %
    % The N5247B is a PNA-X (N524xB). Keysight's N52xxB programming help
    % covers N522xB (PNA), N523xB (PNA-L) and N524xB (PNA-X) as ONE command
    % set, so the N5247B speaks the same SCPI as the N5232B PNA-L that ARES
    % already drives. Verified against the help's "Applicable Models" lists
    % for CALCulate:DATA and the CALCulate:PARameter family.
    %
    % That makes CommandSets/N5247B.json a deliberate no-op: it equals both
    % N5232B.json and VNAInstCtrl's built-in defaults. It exists so the model
    % is documented and so any future PNA-X-only divergence has an obvious
    % home. This test pins that equality — if someone edits one PNA dialect
    % and not the other, or changes the class defaults, it fails here rather
    % than on the bench.
    %
    % NO hardware. Run with:  test_N5247B

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    fprintf("=== N5247B (PNA-X) dialect checks ===\n");

    %% 1. The dialect file loads and every command ARES uses is present
    [vna, t] = makeVNA_("N5247B");
    needed = ["sweep_single", "sweep_continuous", "sweep_hold", ...
              "set_format", "set_byte_order", "format?", "select_trace", ...
              "trace_fdata", "trace_sdata", "freq_axis"];
    for c = needed
        assert(vna.hasCommand(char(c)), "N5247B dialect is missing '%s'", c);
    end
    fprintf("PASS  all %d VNA commands registered\n", numel(needed));

    %% 2. Byte-for-byte identical to the N5232B PNA-L already on the bench
    [pnal, tl] = makeVNA_("N5232B");
    for c = needed
        t.clearLog(); tl.clearLog();
        emit_(vna,  c);
        emit_(pnal, c);
        assert(isequal(string(t.CommandLog), string(tl.CommandLog)), ...
            "'%s' differs between N5247B and N5232B: %s vs %s", c, ...
            strjoin(string(t.CommandLog), " "), strjoin(string(tl.CommandLog), " "));
    end
    fprintf("PASS  every command byte-identical to the N5232B dialect\n");

    %% 3. Spot-check the literal SCPI against the Keysight help
    % CALCulate<cnum>:DATA? <char> with SDATA/FDATA, and
    % CALCulate<cnum>:PARameter:MNUMber[:SELect] <n>.
    t.clearLog();
    vna.selectTrace(3);
    assert(string(t.CommandLog(end)) == "CALC1:PAR:MNUM 3", ...
        "select_trace wrong: %s", t.CommandLog(end));

    t.clearLog(); vna.scpi('trace_sdata');
    assert(string(t.CommandLog(end)) == "CALC1:DATA? SDATA", ...
        "trace_sdata wrong: %s", t.CommandLog(end));

    t.clearLog(); vna.scpi('trace_fdata');
    assert(string(t.CommandLog(end)) == "CALC1:DATA? FDATA", ...
        "trace_fdata wrong: %s", t.CommandLog(end));
    fprintf("PASS  literal SCPI matches the N52xxB help (DATA?, PAR:MNUM)\n");

    %% 4. 4-port trace enumeration works (the PNA-X is a 4-port instrument)
    % These come from VNAInstCtrl's defaults rather than the JSON; the n-port
    % antenna path depends on them, so confirm the dialect does not shadow
    % them with something else.
    assert(vna.hasCommand('trace_count?'),   "trace_count? missing");
    assert(vna.hasCommand('trace_catalog?'), "trace_catalog? missing");
    t.clearLog(); vna.scpi('trace_count?');
    assert(string(t.CommandLog(end)) == "CALC1:PAR:COUN?", ...
        "trace_count? wrong: %s", t.CommandLog(end));
    t.clearLog(); vna.scpi('trace_catalog?');
    assert(string(t.CommandLog(end)) == "CALC1:PAR:CAT:EXT?", ...
        "trace_catalog? wrong: %s", t.CommandLog(end));
    fprintf("PASS  n-port trace enumeration intact (PAR:COUN?, PAR:CAT:EXT?)\n");

    vna.disconnect(); pnal.disconnect();

    %% 5. The database row builds a working controller
    csv = fullfile(here, '..', '..', '..', 'instrumentAddresses.csv');
    tbl = InstrumentFactory.readDatabase(csv);
    rows = tbl(contains(tbl.Description, "N5247B"), :);
    assert(height(rows) == 1, "expected exactly 1 N5247B row, found %d", height(rows));
    assert(rows.Type(1)  == "VNA",          "N5247B should be typed VNA");
    assert(rows.Class(1) == "VNAInstCtrl",  "N5247B should use VNAInstCtrl");

    inst = InstrumentFactory.createFromRow(rows(1,:), "Simulate", true);
    assert(inst.hasCommand('trace_sdata'), "factory-built N5247B lost its dialect");
    delete(inst);
    fprintf("PASS  InstrumentFactory builds the N5247B row with its dialect\n");

    fprintf("=== all N5247B checks passed ===\n");
end

function [vna, t] = makeVNA_(model)
    t = SimTransport("IdnString", "Keysight Technologies," + model + ",SIM,1.0");
    t.BinaryFcn = @(cmd, ~) zeros(1, 402);   % SDATA is interleaved re/im
    vna = VNAInstCtrl("Keysight Technologies", model, "SIM", "Transport", t);
    vna.connect();
    t.clearLog();
end

function emit_(vna, name)
    % Issue one registered command, supplying an argument only where the
    % format string needs one.
    spec = char(name);
    if contains(spec, "select_trace")
        vna.scpi(spec, 1);
    else
        vna.scpi(spec);
    end
end
