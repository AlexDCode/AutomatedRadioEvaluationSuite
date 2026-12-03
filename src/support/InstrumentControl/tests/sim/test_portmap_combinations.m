function test_portmap_combinations()
    %% test_portmap_combinations  —  every port assignment on a 4-port VNA
    %
    % Tries all 7^4 = 2401 maps (each port Unused, or Transmitter / Receiver /
    % Either, as AUT or Reference). Every map either fails PortMap.check() with
    % a clear reason, or runs the full per-position pipeline
    % (computeNPortQuantities -> appendNPortRows) without error, reading ONLY
    % the S-parameters sparamsNeeded() asked for. Counts of each derived
    % quantity are checked against the map. NO hardware. Run with:
    %   test_portmap_combinations
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    addpath(genpath(fullfile(here, '..', '..', '..')));   % .../support/*

    fprintf("=== port map combination checks ===\n");

    options = [ "Unused"      ""
                "Transmitter" "AUT"
                "Transmitter" "Reference"
                "Receiver"    "AUT"
                "Receiver"    "Reference"
                "Either"      "AUT"
                "Either"      "Reference" ];
    nOpt   = size(options, 1);
    nPorts = 4;
    rng(7);

    nValid = 0;
    reasons = containers.Map();
    wideChecked = 0;

    for code = 0:(nOpt^nPorts - 1)
        pick = mod(floor(code ./ nOpt.^(0:nPorts-1)), nOpt) + 1;

        pm = PortMap(nPorts);
        for p = 1:nPorts
            if options(pick(p), 1) == "Unused", continue; end
            pm.setPort(p, options(pick(p), 1), options(pick(p), 2));
        end

        [ok, title] = pm.check();
        if ~ok
            if isKey(reasons, title), reasons(title) = reasons(title) + 1;
            else, reasons(title) = 1; end
            continue;
        end
        nValid = nValid + 1;

        % Fake sweep: only the names the map asks for, so a quantity that
        % reads an S-parameter the map forgot to request throws here.
        nf = 1 + 4 * mod(code, 2);                % alternate 1-point and 5-point
        fHz = linspace(1e9, 2e9, nf)';
        if nf == 1, fHz = 1.5e9; end
        names = pm.sparamsNeeded();
        S = containers.Map('KeyType', 'char', 'ValueType', 'any');
        for k = 1:numel(names)
            S(char(names(k))) = 0.3 * (rand(nf, 1) + 1i * rand(nf, 1));
        end

        % Reference gain on odd reference ports only (covers with + without).
        refGains = containers.Map('KeyType', 'double', 'ValueType', 'any');
        for rp = pm.referencePorts()
            if mod(rp, 2) == 1
                refGains(rp) = struct('freqHz', [0.5e9; 2.5e9], 'gaindBi', [5; 7]);
            end
        end

        q = computeNPortQuantities(fHz, S, pm, 1.0, refGains);
        T = appendNPortRows(createNPortResultsTable(), 0, 0, q);
        assert(height(T) > 0, "map %s produced no rows", mapLabel_(pm));

        % Expected links from the test's own copy of the direction rule.
        tx = pm.transmitPorts();  aut = pm.autPorts();
        paths = pm.paths();
        L = expectedLinks_(pm);
        nPaths = size(L, 1);  nGain = 0;
        for k = 1:nPaths
            t = L(k, 1);  r = L(k, 2);
            if pm.roleAtPort(t) ~= pm.roleAtPort(r)
                refEnd = r;
                if pm.isReferencePort(t), refEnd = t; end
                nGain = nGain + isKey(refGains, refEnd);
            end
        end

        assert(numel(paths) == nPaths, "paths count wrong for %s", mapLabel_(pm));
        assert(isequal(sortrows([[paths.TxPort]' [paths.RxPort]']), sortrows(L)), ...
            "link directions wrong for %s", mapLabel_(pm));
        assert(numel(q.insertionLoss) == nPaths, "insertion loss count wrong for %s", mapLabel_(pm));
        assert(numel(q.pathGains) == nGain, "gain count wrong for %s", mapLabel_(pm));
        assert(numel(q.reciprocity) == nPaths, "reciprocity count wrong for %s", mapLabel_(pm));
        assert(numel(q.efficiency) == numel(intersect(tx, aut)), "efficiency count wrong for %s", mapLabel_(pm));
        assert(numel(q.returnLoss) == numel(pm.usedPorts()), "return loss count wrong for %s", mapLabel_(pm));
        for g = q.pathGains
            assert(g.TxPort ~= g.RxPort, "gain path on a single port");
            assert(pm.isReferencePort(g.RefPort) && ~pm.isReferencePort(g.AUTPort), "gain ends swapped");
            assert(numel(g.GaindBi) == nf, "gain length should match the sweep");
        end

        % Round-trip a sample of maps through the saved wide format.
        if mod(nValid, 23) == 0
            wtmp = [tempname '.csv'];
            writecell(nportLongToWide(T), wtmp);
            L = nportReadWide(wtmp);
            delete(wtmp);
            assert(isequal(sort(unique(string(L.Quantity))), sort(unique(string(T.Quantity)))), ...
                "quantities lost in wide round trip for %s", mapLabel_(pm));
            wideChecked = wideChecked + 1;
        end
    end

    fprintf("PASS  %d of %d maps valid; all ran the full pipeline without error\n", ...
        nValid, nOpt^nPorts);
    k = keys(reasons);
    for i = 1:numel(k)
        fprintf("      rejected %4d maps: %s\n", reasons(k{i}), k{i});
    end
    fprintf("PASS  %d sampled maps round-tripped through the saved wide format\n", wideChecked);

    %% The old crash: two AUT transmitters (efficiency needs S21 and S12).
    pm = PortMap(4);
    pm.setPort(1, "Transmitter", "AUT");
    pm.setPort(2, "Transmitter", "AUT");
    pm.setPort(3, "Receiver",    "Reference");
    need = pm.sparamsNeeded();
    assert(all(ismember(["S21" "S12"], need)), "AUT-AUT coupling must be requested");
    fprintf("PASS  two AUT transmitters request S21 + S12 (old crash fixed)\n");

    %% The chamber case: AUT and reference both receiving gives no path...
    pm = PortMap(4);
    pm.setPort(1, "Receiver", "Reference");
    pm.setPort(3, "Receiver", "AUT");
    assert(~pm.check(), "two receivers should have no path");
    % ...but an Either AUT turns into the transmitter.
    pm.setPort(3, "Either", "AUT");
    assert(pm.check(), "Either AUT + receiving reference should be valid");
    p = pm.paths();
    assert(isscalar(p) && p.TxPort == 3 && p.RxPort == 1 && p.IsGainPath, ...
        "Either AUT should transmit to the reference (S13)");
    % Either next to a Transmitter receives instead.
    pm.setPort(1, "Transmitter", "Reference");
    p = pm.paths();
    assert(isscalar(p) && p.TxPort == 1 && p.RxPort == 3, "Either AUT should receive from a transmitter");
    % Two Either ports: the AUT drives.
    pm.setPort(1, "Either", "Reference");
    p = pm.paths();
    assert(isscalar(p) && p.TxPort == 3, "between two Either ports the AUT should drive");
    fprintf("PASS  Either takes the direction its partner needs (AUT drives Either-Either)\n");

    fprintf("=== all port map combination checks passed ===\n");
end

function L = expectedLinks_(pm)
    % Independent copy of the link rule: [TxPort RxPort] per linked pair.
    used = pm.usedPorts();
    L = zeros(0, 2);
    for a = 1:numel(used)
        for b = a + 1:numel(used)
            p = used(a);  q = used(b);
            dp = pm.directionAtPort(p);  dq = pm.directionAtPort(q);
            if dp == dq && dp ~= "Either"
                continue;                                  % Tx-Tx or Rx-Rx
            elseif dp == "Transmitter" || dq == "Receiver"
                L(end + 1, :) = [p q]; %#ok<AGROW>        % p drives
            elseif dq == "Transmitter" || dp == "Receiver"
                L(end + 1, :) = [q p]; %#ok<AGROW>        % q drives
            elseif pm.roleAtPort(q) == "AUT" && pm.roleAtPort(p) ~= "AUT"
                L(end + 1, :) = [q p]; %#ok<AGROW>        % Either-Either: AUT drives
            else
                L(end + 1, :) = [p q]; %#ok<AGROW>
            end
        end
    end
end

function s = mapLabel_(pm)
    parts = strings(1, 0);
    for e = pm.Ports
        parts(end + 1) = sprintf("%d:%s/%s", e.Port, e.Direction, e.Role); %#ok<AGROW>
    end
    s = strjoin(parts, " ");
end
