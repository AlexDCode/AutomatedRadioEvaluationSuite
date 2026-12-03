function test_PortMap()
    %% test_PortMap  —  headless checks for the n-port PortMap data model
    %
    % Phase 1 of n-port VNA support. Each used port has a Direction
    % (Transmitter/Receiver) AND a Role (AUT/Reference); a Reference carries a
    % gain file+column. Validates the derived S-parameter structure,
    % validation, serialization, and config integration. NO hardware.
    % Run with:  test_PortMap
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));        % .../InstrumentControl

    fprintf("=== PortMap checks ===\n");

    %% 1. Legacy 2-port default (port 1 Tx/AUT, port 2 Rx/AUT, no reference)
    pm = PortMap.legacyTwoPort();
    assert(pm.NumPorts == 2, "legacy map should be 2-port");
    assert(isequal(pm.transmitPorts(), 1), "legacy transmitter must be port 1");
    assert(isequal(pm.receivePorts(), 2), "legacy receiver must be port 2");
    assert(pm.isLegacyTwoPort(), "default 2-port must be recognised as legacy");
    [ok, ~, msg] = pm.check();
    assert(ok, "legacy map should validate: " + msg);
    fprintf("PASS  legacyTwoPort (Tx=1, Rx=2) + validation\n");

    %% 2. Build a 4-port map: Tx/AUT=1, Rx/AUT=2, Rx/Reference=3
    pm = PortMap(4);
    pm.setPort(1, "Transmitter", "AUT");
    pm.setPort(2, "Receiver",    "AUT");
    pm.setPort(3, "Receiver",    "Reference", "horn_cal.csv", "Gain (dBi)");
    assert(isequal(pm.transmitPorts(), 1), "transmitter should be port 1");
    assert(isequal(pm.receivePorts(), [2 3]), "receivers should be [2 3]");
    assert(isequal(pm.autPorts(), [1 2]), "AUT ports should be [1 2]");
    assert(isequal(pm.referencePorts(), 3), "reference should be port 3");
    assert(isequal(pm.usedPorts(), [1 2 3]), "used ports should be [1 2 3]");
    [ok, ~, msg] = pm.check();
    assert(ok, "4-port map should validate: " + msg);
    fprintf("PASS  Direction + Role assignment builds/validates\n");

    %% 3. Paths: which Tx->Rx are gain paths (cross AUT<->Reference)
    p = pm.paths();
    assert(numel(p) == 2, "expected 2 Tx->Rx paths");
    g = p([p.IsGainPath]);
    assert(numel(g) == 1 && g.SParamFwd == "S31", "only S31 should be a gain path");
    assert(g.RefPort == 3 && g.AUTPort == 1, "gain path ends misidentified");
    ng = p(~[p.IsGainPath]);
    assert(ng.SParamFwd == "S21", "S21 (AUT->AUT through) should not be a gain path");
    fprintf("PASS  paths() flags AUT<->Reference crossings as gain paths\n");

    %% 4. Reciprocity pairs + needed S-parameters
    rp = pm.reciprocityPairs();
    assert(isequal(string({rp.SParamFwd}), ["S21" "S31"]), "recip fwd labels wrong");
    need = pm.sparamsNeeded();
    expected = sort(["S11" "S22" "S33" "S21" "S12" "S31" "S13"]);
    assert(isequal(need, expected), "sparamsNeeded set wrong");
    fprintf("PASS  reciprocityPairs() + sparamsNeeded() (self + Tx<->Rx dirs)\n");

    %% 5. Validation catches bad maps
    bad = PortMap(4); bad.setPort(1,"Receiver","AUT"); bad.setPort(2,"Receiver","AUT");
    assert(~bad.check(), "map with no transmitter must fail");

    bad = PortMap(4); bad.setPort(1,"Transmitter","AUT"); bad.setPort(2,"Transmitter","AUT");
    assert(~bad.check(), "map with no receiver must fail");

    bad = PortMap(4); bad.setPort(1,"Transmitter","Reference"); bad.setPort(2,"Receiver","Reference");
    assert(~bad.check(), "map with no AUT must fail");

    bad = PortMap(4);
    bad.setPort(1,"Transmitter","AUT"); bad.setPort(2,"Receiver","Reference","f.csv","");
    assert(~bad.check(), "gain file without a column must fail");

    bad = PortMap(2);
    bad.setPort(1,"Transmitter","AUT"); bad.setPort(5,"Receiver","AUT");
    assert(~bad.check(), "out-of-range port must fail validation");

    % Reference gain is OPTIONAL: a reference with no gain file is valid.
    okmap = PortMap(4);
    okmap.setPort(1,"Transmitter","AUT"); okmap.setPort(2,"Receiver","Reference");
    assert(okmap.check(), "reference WITHOUT a gain file should be valid (gain optional)");
    fprintf("PASS  validation: rejects bad maps, allows reference w/o gain file\n");

    %% 6. Per-port (uitable) round trip (Port/Direction/Role; gain is separate)
    T = pm.toPortRows();
    assert(height(T) == 4 && T.Direction(4) == "Unused", "port 4 should read Unused");
    assert(iscategorical(T.Direction) && iscategorical(T.Role), ...
        "Direction/Role must be categorical (App Designer in-cell dropdowns)");
    pm2 = PortMap.fromUITable(T);
    assert(isequal(pm2.transmitPorts(), 1) && isequal(pm2.autPorts(), [1 2]) ...
        && isequal(pm2.referencePorts(), 3), ...
        "fromUITable did not reconstruct direction/role");
    fprintf("PASS  toPortRows/fromUITable round trip (categorical direction+role)\n");

    %% 7. JSON round trip
    tmp = [tempname '.json'];
    cleaner = onCleanup(@() delete(tmp));
    pm.saveToJSON(tmp);
    pm3 = PortMap.loadFromJSON(tmp);
    assert(isequal(pm3.autPorts(), [1 2]) && isequal(pm3.referencePorts(), 3), ...
        "JSON round trip lost direction/role");
    assert(isequal(pm3.sparamsNeeded(), expected), "JSON round trip changed derived set");
    [gf3, gc3] = pm3.gainSourceAtPort(3);
    assert(gf3 == "horn_cal.csv" && gc3 == "Gain (dBi)", "JSON round trip lost reference gain");
    fprintf("PASS  saveToJSON/loadFromJSON preserves the map (incl. gain)\n");

    %% 8. Config integration + JSON
    cfg = fullyValidConfig_();
    cfg.PortMapping = pm;
    assert(cfg.validate(), "valid config + valid map should pass");
    cfg.PortMapping = bad;
    assert(~cfg.validate(), "config must fail when its port map is invalid");
    cfg.PortMapping = pm;
    ctmp = [tempname '.json'];
    cleaner2 = onCleanup(@() delete(ctmp));
    cfg.saveToJSON(ctmp);
    cfg2 = AntennaMeasurementConfig.loadFromJSON(ctmp);
    assert(~isempty(cfg2.PortMapping) && isequal(cfg2.PortMapping.autPorts(), [1 2]), ...
        "config JSON dropped/mangled the port map");
    fprintf("PASS  config.validate() + JSON round trip carry the port map\n");

    fprintf("=== all PortMap checks passed ===\n");
end

function cfg = fullyValidConfig_()
    cfg = AntennaMeasurementConfig();
    cfg.StartFrequency  = 1000;  cfg.EndFrequency = 2000;
    cfg.SweepPoints     = 201;   cfg.SmoothingPoints = 0;
    cfg.AntennaSize     = 0.1;
    cfg.TableStartAngle = 0; cfg.TableStepAngle = 5; cfg.TableEndAngle = 90;
    cfg.TableSpeed = 3; cfg.ThetaMode = "Sweep";
    cfg.TowerStartAngle = 0; cfg.TowerStepAngle = 5; cfg.TowerEndAngle = 90;
    cfg.TowerSpeed = 3; cfg.PhiMode = "Sweep";
end
