function results = probe_M9411A(resource)
    %% probe_M9411A  —  read-only bring-up probe for the Keysight M9411A VXT
    %
    % Answers the questions the M9411A dialect was written against but that
    % could only be settled on the actual instrument:
    %
    %   1. Which X-Apps Mode is the box sitting in, and is SA mode licensed?
    %      ARES's PA analyzer path sends :INIT:SAN / :INIT:ACP / :INIT:OBW and
    %      reads :SWE:POIN?, none of which exist in BASIC (IQ Analyzer) mode.
    %      *RST will not rescue this — it is a Mode Preset, not a Mode change.
    %
    %   2. Does the VXT's parser tolerate the ":SOURce1" / ":OUTPut1" numeric
    %      suffix the SMW200A dialect uses? Keysight documents the VXT source
    %      as :SOURce / :OUTPut with no suffix, but some parsers accept 1 as
    %      equivalent. This decides how severe the pre-migration bug was.
    %
    %   3. What does :SOUR:RAD:ARB:CAT? actually return? The waveform
    %      pre-validation planned for configureDigitalModulation has to parse
    %      it, and guessing the format is how you ship a broken parser.
    %
    %   4. What sample rate did the loaded waveform's header apply?
    %
    % SAFETY: queries only, with ONE exception — it writes ":OUTPut1:STATe 0",
    % i.e. RF OFF. That is the exact command ARES's safety path used to send,
    % and 0 is the safe direction, so probing it cannot enable RF. Nothing here
    % turns anything on.
    %
    % USAGE:
    %   results = probe_M9411A()                       % address from the ARES DB
    %   results = probe_M9411A("TCPIP0::localhost::hislip5::INSTR")
    %
    % OUTPUT:
    %   results - table of Check / Command / Response / Error / Verdict

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    if nargin < 1 || strlength(string(resource)) == 0
        resource = addressFromDatabase_(here);
    end
    resource = string(resource);

    fprintf("=== M9411A VXT probe ===\nResource: %s\n\n", resource);

    inst = SCPIInstrument("Keysight Technologies", "M9411A", resource, ...
        "InstType", "Analyzer", "TimeoutSec", 10);
    inst.connect();
    cleanup = onCleanup(@() inst.disconnect());
    fprintf("IDN: %s\n\n", inst.IDN);

    rows = cell(0, 5);

    % --- 1. Mode ------------------------------------------------------------
    rows(end+1,:) = probeQuery_(inst, "Current mode",   ":INSTrument:SELect?");
    rows(end+1,:) = probeQuery_(inst, "Licensed modes", ":INSTrument:CATalog?");

    % --- 2. Does the SMW numeric suffix parse? ------------------------------
    % The write below is RF OFF, the safe direction.
    rows(end+1,:) = probeWrite_(inst, "OUTPut1 suffix (RF off)", ":OUTPut1:STATe 0");
    rows(end+1,:) = probeQuery_(inst, "OUTPut1 suffix (query)",  ":OUTPut1:STATe?");
    rows(end+1,:) = probeQuery_(inst, "SOURce1 suffix (query)",  ":SOURce1:FREQuency:CW?");
    % Documented no-suffix forms, as a control: these must succeed.
    rows(end+1,:) = probeQuery_(inst, "OUTPut  (no suffix)",     ":OUTPut:STATe?");
    rows(end+1,:) = probeQuery_(inst, "SOURce  (no suffix)",     ":SOURce:FREQuency:CW?");
    % The subsystem that certainly does not exist on a VXT.
    rows(end+1,:) = probeQuery_(inst, "SMW DMODulation subsys",  ":SOURce1:RADio:DMODulation:ARB:STATe?");

    % --- 3/4. ARB state ------------------------------------------------------
    rows(end+1,:) = probeQuery_(inst, "ARB catalog",      ":SOURce:RADio:ARB:CATalog?");
    rows(end+1,:) = probeQuery_(inst, "ARB waveform",     ":SOURce:RADio:ARB:WAVeform?");
    rows(end+1,:) = probeQuery_(inst, "ARB sample clock", ":SOURce:RADio:ARB:SCLock:RATE?");
    rows(end+1,:) = probeQuery_(inst, "ARB state",        ":SOURce:RADio:ARB:STATe?");

    % --- Analyzer commands ARES relies on ------------------------------------
    rows(end+1,:) = probeQuery_(inst, "Sweep points",  ":SWE:POIN?");
    rows(end+1,:) = probeQuery_(inst, "Center freq",   ":FREQ:RF:CENT?");
    rows(end+1,:) = probeQuery_(inst, "Span",          ":FREQ:SPAN?");
    rows(end+1,:) = probeQuery_(inst, "Source port",   ":FEED:RF:PORT:OUTPut?");
    rows(end+1,:) = probeQuery_(inst, "Input port",    ":FEED:RF:PORT?");

    results = cell2table(rows, "VariableNames", ...
        {'Check', 'Command', 'Response', 'Error', 'Verdict'});

    fprintf("\n");
    disp(results);
    fprintf("\nInterpretation:\n");
    fprintf("  - 'Current mode' must read SA for the ARES PA analyzer path.\n");
    fprintf("  - If the SOURce1/OUTPut1 rows say REJECTED, the pre-migration\n");
    fprintf("    ARES safety shutdown never actually turned this VXT's RF off.\n");
    fprintf("  - Paste the 'ARB catalog' response back before the waveform\n");
    fprintf("    pre-validation parser is written.\n");
end

function row = probeQuery_(inst, label, cmd)
    inst.scpi('cls');
    resp = ""; verdict = "OK";
    try
        resp = strtrim(string(inst.writeread(char(cmd))));
    catch ME
        resp = "<no response: " + string(ME.identifier) + ">";
        verdict = "TIMEOUT";
    end
    [code, msg] = inst.checkError();
    if ~isnan(code) && code ~= 0
        verdict = "REJECTED";
    end
    row = {string(label), string(cmd), resp, sprintf("%d %s", code, msg), verdict};
    fprintf("  %-24s %-40s -> %s [%s]\n", label, cmd, resp, verdict);
end

function row = probeWrite_(inst, label, cmd)
    inst.scpi('cls');
    verdict = "OK";
    try
        inst.write(char(cmd));
    catch ME
        verdict = "TIMEOUT:" + string(ME.identifier);
    end
    [code, msg] = inst.checkError();
    if ~isnan(code) && code ~= 0
        verdict = "REJECTED";
    end
    row = {string(label), string(cmd), "<write>", sprintf("%d %s", code, msg), verdict};
    fprintf("  %-24s %-40s -> <write>  [%s]\n", label, cmd, verdict);
end

function resource = addressFromDatabase_(here)
    % Pull the M9411A address out of the ARES instrument database so the probe
    % tests the same string the app will actually connect with.
    csv = fullfile(here, '..', '..', '..', 'instrumentAddresses.csv');
    tbl = InstrumentFactory.readDatabase(csv);
    hit = tbl(contains(tbl.Description, "M9411A"), :);
    if isempty(hit)
        error("probe_M9411A:NotInDatabase", ...
            "No M9411A row in %s — pass the resource string explicitly.", csv);
    end
    resource = hit.Address(1);
end
