function test_positioner_wait()
    %% test_positioner_wait  —  the positioner waits for real arrival
    %
    % Chamber data (test2.csv, 2026-11) showed readings taken while the tower
    % was still turning: waitUntilStill trusted *OPC? alone. These checks run
    % AntennaPositioner against a simulated EMCenter whose *OPC? answers 1
    % immediately, and confirm the wait still holds until DIR?/CP? agree, that
    % a stalled axis is re-sent once and then reported, and that scans are
    % ordered one phi cut at a time. Checks 6-13 run against a simulated
    % EMCenter that queues its replies and answers every move with "OK", as
    % the real one does (the 2026-11-11 chamber run froze because those
    % answers were never read). NO hardware. Run with:
    %   test_positioner_wait
    %
    % Prints PASS lines; throws on the first failed assertion.

    here = fileparts(mfilename('fullpath'));
    addpath(genpath(fullfile(here, '..', '..', '..')));   % .../support/*

    fprintf("=== positioner wait checks ===\n");

    %% 1. *OPC? lies (always 1): wait until the tower actually gets there
    sim = simAxes_(struct('stepDeg', 30));        % 30 deg per position poll
    pos = makePositioner_(sim);
    pos.moveTo(0, 90);
    pos.waitUntilStill();
    assert(sim.phi() == 90 && sim.theta() == 0, "wait returned before the tower arrived");
    fprintf("PASS  waits for CP?/DIR? arrival even when *OPC? answers 1 at once\n");

    %% 2. A dropped move is re-sent once
    sim = simAxes_(struct('stepDeg', 30, 'dropFirstTowerMove', true));
    pos = makePositioner_(sim);
    pos.StallSec = 0.2;
    pos.moveTo(0, 90);
    pos.waitUntilStill();
    assert(sim.phi() == 90, "dropped tower move should be re-sent and completed");
    assert(sum(contains(sim.log(), "1B:SK 90")) == 2, "tower move should be sent exactly twice");
    fprintf("PASS  a dropped move is re-sent once and then completes\n");

    %% 3. An axis that never gets there is an error, not a bad measurement
    sim = simAxes_(struct('stepDeg', 30, 'towerStuckAt', 45));
    pos = makePositioner_(sim);
    pos.StallSec = 0.2;
    pos.moveTo(0, 90);
    threw = "";
    try
        pos.waitUntilStill();
    catch ME
        threw = ME.identifier;
    end
    assert(threw == "AntennaPositioner:OffTarget", "stuck tower should raise OffTarget");
    fprintf("PASS  a tower stuck short of its target raises OffTarget\n");

    %% 4. Odd DIR?/CP? replies never hang the wait
    sim = simAxes_(struct('stepDeg', 1000, 'garbageReplies', true));
    pos = makePositioner_(sim);
    pos.moveTo(10, 0);
    pos.TimeoutSec = 5;
    pos.waitUntilStill();
    fprintf("PASS  unparseable DIR?/CP? replies fall back to *OPC? without hanging\n");

    %% 5. Scan order: one phi cut at a time
    P = createAntennaParametersTable(-90:30:90, [0 90]);
    phi = P.("Phi (deg)");
    assert(nnz(diff(phi) ~= 0) == 1, "tower should turn once between the two cuts");
    assert(issorted(P.("Theta (deg)")(phi == 0)) && issorted(P.("Theta (deg)")(phi == 90)), ...
        "theta should ascend within each cut");
    P = createAntennaParametersTable(-90:30:90, [0 90], "0to360");
    assert(isequal(P.("Theta (deg)")(P.("Phi (deg)") == 0)', [0 30 60 90 -90 -60 -30]), ...
        "0to360 cut should follow the turntable's own order");
    fprintf("PASS  positions are ordered one phi cut at a time\n");

    %% 6-13. The real EMCenter conversation
    % The chamber run of 2026-11-11 froze at its first position. The EMCenter
    % answers every SK / SPEED / ST with "OK" (or "ERROR n"); those lines
    % were never read, so each query got an older reply (*OPC? was handed
    % "OK", then an angle, and so on). The simulator below queues replies
    % the way the controller does, which the checks above cannot show. The
    % positioner now sends one command and reads its one reply at a time.

    %% 6. A scan like the measurement loop: every wait ends on target, in step
    sim = emcenterSim_(struct());
    pos = makePositioner_(sim);
    pos.setSpeeds(50, 50);
    scan = [-90 0; -60 0; -30 0; 0 0; 30 90; 60 90; 90 90];
    for i = 1:size(scan, 1)
        pos.moveTo(scan(i, 1), scan(i, 2));
        pos.waitUntilStill('OnPoll', @() drawnow);
        assert(sim.theta() == scan(i, 1) && sim.phi() == scan(i, 2), ...
            "wait %d returned at (%g, %g), not (%g, %g)", i, sim.theta(), sim.phi(), scan(i, 1), scan(i, 2));
        assert(isempty(sim.pending()), "wait %d left %d replies unread", i, numel(sim.pending()));
    end
    pos.moveTo(0, 0);
    assert(isempty(sim.pending()), "the return move left replies unread");
    assert(nnz(startsWith(sim.log(), "1A:SK")) == size(scan, 1) + 1, "no seek should need re-sending");
    assert(nnz(sim.log() == "*IDN?") == 1, "the positioner must not send *IDN? (the chamber EMCenter loses replies around it)");
    fprintf("PASS  7-position scan against an EMCenter that answers OK: on target, nothing left unread\n");

    %% 7. Replies left unread by other code (the app's manual move buttons)
    sim = emcenterSim_(struct());
    pos = makePositioner_(sim);
    t = sim.transport;
    t.writeLine("1A:SPEED 50");     % commands whose answers nobody read:
    t.writeLine("1A:SK 30");        % two "OK"s,
    t.writeLine("1A:CP?");          % two angles (the table reaches 30),
    t.writeLine("1A:CP?");
    t.writeLine("1A:*OPC?");        % and two "1"s, the kind that end a wait early
    t.writeLine("1B:*OPC?");
    stale = sim.pending();
    assert(numel(stale) == 6 && stale(end) == "1", ...
        "test setup: expected six stale replies ending in 1");
    pos.moveTo(-45, 90);
    pos.waitUntilStill();
    assert(sim.theta() == -45 && sim.phi() == 90, "stale replies ended the wait early or stalled it");
    assert(isempty(sim.pending()), "stale replies should be cleared");
    fprintf("PASS  stale replies from other code are cleared before the wait\n");

    %% 8. A seek the controller refuses is reported with its own words
    sim = emcenterSim_(struct('limitDeg', 100));
    pos = makePositioner_(sim);
    pos.StallSec = 0.2;
    msg = "";  id = "";
    w = warning('off', 'AntennaPositioner:CommandRefused');
    try
        pos.moveTo(150, 0);
        pos.waitUntilStill();
    catch ME
        id = ME.identifier;  msg = string(ME.message);
    end
    warning(w);
    assert(id == "AntennaPositioner:OffTarget", "a refused seek should end in OffTarget, got '%s'", id);
    assert(contains(msg, "ERROR 2") && contains(msg, "1A:SK 150"), ...
        "the error should quote the controller's refusal: %s", msg);
    assert(isempty(sim.pending()), "a refused seek left replies unread");
    fprintf("PASS  a refused seek raises OffTarget and quotes the controller (ERROR 2)\n");

    %% 9. Position replies that carry a unit
    sim = emcenterSim_(struct('units', " DEGREES"));
    pos = makePositioner_(sim);
    pos.moveTo(45, 90);
    pos.waitUntilStill();
    assert(sim.theta() == 45 && sim.phi() == 90, "unit-suffixed CP? replies should still parse");
    assert(pos.getTheta() == 45 && pos.getPhi() == 90, "getTheta/getPhi should read the angle");
    fprintf("PASS  CP? replies with a unit (""45.0 DEGREES"") are read correctly\n");

    %% 10. Cancel stops both axes and leaves the link clean
    sim = emcenterSim_(struct('stepDeg', 1));
    pos = makePositioner_(sim);
    pos.moveTo(90, 90);
    polls = 0;
    canceled = pos.waitUntilStill('CancelFcn', @() cancelAfter_(3));
    assert(canceled, "CancelFcn should cancel the wait");
    assert(any(sim.log() == "1A:ST") && any(sim.log() == "1B:ST"), "cancel should stop both axes");
    assert(isempty(sim.pending()), "cancel left replies unread");
    fprintf("PASS  cancel sends both stops and reads their answers\n");

    %% 11. Speed is sent in a form the controller accepts
    sim = emcenterSim_(struct());
    pos = makePositioner_(sim);
    pos.setSpeeds(63.7255, 50);
    assert(any(sim.log() == "1A:SPEED 63.7") && any(sim.log() == "1B:SPEED 50"), ...
        "speeds should be sent as plain percentages: %s", join(sim.log(), " | "));
    assert(isempty(sim.pending()), "setSpeeds left replies unread");
    fprintf("PASS  slider speeds are sent as ""SPEED 63.7"", not exponent notation\n");

    %% 12. A controller that answers queries only (no OK) still works
    sim = emcenterSim_(struct('acks', false));
    pos = makePositioner_(sim);
    pos.setSpeeds(50, 50);
    pos.moveTo(-30, 90);
    pos.waitUntilStill();
    assert(sim.theta() == -30 && sim.phi() == 90, "wait should not depend on OK answers");
    assert(isempty(sim.pending()), "no-ack controller: replies left unread");
    fprintf("PASS  works the same when the controller does not answer OK\n");

    %% 13. A reply that slips in mid-wait is noticed and cleared
    sim = emcenterSim_(struct('stepDeg', 5));
    t = sim.transport;
    pos = makePositioner_(sim);
    pos.moveTo(60, 90);
    polls = 0;
    pos.waitUntilStill('OnPoll', @() injectAt_(2));   % someone else sends a command mid-wait
    assert(sim.theta() == 60 && sim.phi() == 90, "an unread reply mid-wait threw the wait off");
    assert(isempty(sim.pending()), "the injected reply should have been cleared");
    fprintf("PASS  an unread reply appearing mid-wait is detected and cleared\n");

    %% 14-17. Moves started by hand (the app's Move to Angle and Stop buttons)

    %% 14. A manual table move waits for the table only and reads every answer
    sim = emcenterSim_(struct());
    pos = makePositioner_(sim);
    pos.setTableSpeed(40);
    pos.moveTheta(60);
    assert(pos.waitForAxis("table", 'OnPoll', @() drawnow), "a manual move should report arrival");
    assert(sim.theta() == 60 && isempty(sim.pending()), "manual move: wrong angle or unread replies");
    assert(~any(startsWith(sim.log(), "1B:")), "a table move should not touch the tower");
    fprintf("PASS  a manual table move waits for the table and reads every answer\n");

    %% 15. Stop pressed during a manual move ends the wait; nothing is re-sent
    sim = emcenterSim_(struct('stepDeg', 1));
    pos = makePositioner_(sim);
    stopper = makePositioner_(sim);     % the Stop button builds its own positioner
    pos.StallSec = 5;
    pos.moveTheta(90);
    polls = 0;
    tStart = tic;
    arrived = pos.waitForAxis("table", 'OnPoll', @() stopAt_(5));
    assert(~arrived, "a stopped move should not report arrival");
    assert(sim.theta() > 0 && sim.theta() < 90, "the table should stop part way, not at %g", sim.theta());
    assert(nnz(startsWith(sim.log(), "1A:SK")) == 1, "the wait must not re-send a move the operator stopped");
    assert(toc(tStart) < pos.StallSec, "the wait should end as soon as the table stops");
    assert(isempty(sim.pending()), "stop during a manual move left replies unread");
    fprintf("PASS  Stop during a manual move ends the wait at once and nothing is re-sent\n");

    %% 16. A manual move the controller refuses can be shown to the operator
    sim = emcenterSim_(struct('limitDeg', 100));
    pos = makePositioner_(sim);
    w = warning('off', 'AntennaPositioner:CommandRefused');
    pos.moveTheta(150);
    warning(w);
    assert(contains(pos.lastRefusal("table"), "ERROR 2") && pos.lastRefusal("tower") == "", ...
        "lastRefusal should quote the controller, for the table only");
    pos.moveTheta(50);
    assert(pos.lastRefusal("table") == "", "an accepted move should clear the refusal");
    fprintf("PASS  a refused manual move is reported with the controller's answer (ERROR 2)\n");

    %% 17. A manual move that never starts gives up after StallSec
    sim = emcenterSim_(struct('frozen', true));
    pos = makePositioner_(sim);
    pos.StallSec = 0.3;
    pos.moveTheta(45);
    tStart = tic;
    arrived = pos.waitForAxis("table");
    waited = toc(tStart);
    assert(~arrived && waited >= 0.3 && waited < 5, "should give up after StallSec, waited %.2f s", waited);
    assert(nnz(startsWith(sim.log(), "1A:SK")) == 1 && isempty(sim.pending()), ...
        "a move that never starts: no re-send, nothing unread");
    fprintf("PASS  a manual move that never starts gives up after StallSec without re-sending\n");

    %% 18. The chamber EMCenter's habit: a new command discards unread replies
    % Measured 2026-11-13: a reply still unread when a later command arrives
    % is thrown away. One command, one reply at a time never loses anything.
    sim = emcenterSim_(struct('discardUnread', true));
    pos = makePositioner_(sim);
    pos.setSpeeds(50, 50);
    for target = [-60 0; 30 90; 0 0]'
        pos.moveTo(target(1), target(2));
        pos.waitUntilStill();
        assert(sim.theta() == target(1) && sim.phi() == target(2), "discardUnread: wait returned off target");
    end
    pos.moveTheta(45);
    assert(pos.waitForAxis("table"), "discardUnread: manual move should arrive");
    pos.moveTo(90, 90);
    polls = 0;
    assert(pos.waitUntilStill('CancelFcn', @() cancelAfter_(1)), "discardUnread: cancel should work");
    assert(any(sim.log() == "1A:ST") && any(sim.log() == "1B:ST"), "discardUnread: both stops must be sent");
    fprintf("PASS  works when the controller discards unread replies, as the chamber EMCenter does\n");

    fprintf("=== all positioner wait checks passed ===\n");

    function tf = cancelAfter_(n)
        polls = polls + 1;
        tf = polls > n;
    end

    function stopAt_(n)
        polls = polls + 1;
        if polls == n
            stopper.stopTable();
        end
    end

    function injectAt_(n)
        polls = polls + 1;
        if polls == n
            t.writeLine("1B:SPEED 40");   % its "OK" is left unread on the link
        end
    end
end

function pos = makePositioner_(sim)
    em = SCPIInstrument("auto", "EMCenter", "SIM", "Transport", sim.transport);
    em.connect();
    pos = AntennaPositioner(em);
    pos.PollDelaySec = 0.01;
    pos.TimeoutSec = 10;
end

function sim = emcenterSim_(opt)
    % Simulated EMCenter that talks the way the real one does (EMControl
    % 7006-001 manual). Replies queue in order. SK / SPEED / ST are answered
    % "OK", or "ERROR n" when refused. *OPC? answers 0 while moving and 1
    % when done, DIR? answers +1 / -1 / 0, CP? answers the angle, and *IDN?
    % identifies the mainframe. Each CP? poll moves an axis stepDeg toward
    % its target. Options: stepDeg (30), acks (true; false = no "OK"),
    % limitDeg (Inf; seeks beyond +/-limitDeg get ERROR 2 / ERROR 3),
    % units ("" ; text appended to CP? replies), frozen (false; true = seeks
    % are answered "OK" but the axis never moves), discardUnread (false;
    % true = a new command throws away replies not read yet).
    if ~isfield(opt, 'stepDeg'),  opt.stepDeg = 30;   end
    if ~isfield(opt, 'acks'),     opt.acks = true;    end
    if ~isfield(opt, 'limitDeg'), opt.limitDeg = Inf; end
    if ~isfield(opt, 'units'),    opt.units = "";     end
    if ~isfield(opt, 'frozen'),   opt.frozen = false; end
    if ~isfield(opt, 'discardUnread'), opt.discardUnread = false; end

    cur = containers.Map({'A', 'B'}, {0, 0});
    tgt = containers.Map({'A', 'B'}, {0, 0});
    t = SimTransport("IdnString", "ETS-Lindgren EMCenter version 1.4.12");
    t.QueueReplies = true;
    t.ResponseFcn = @respond;
    sim.transport = t;
    sim.theta   = @() cur('A');
    sim.phi     = @() cur('B');
    sim.log     = @() t.CommandLog;
    sim.pending = @() t.PendingReplies;

    function s = respond(cmd)
        s = "";
        if opt.discardUnread, t.flush(); end
        tok = regexp(char(cmd), '^1([AB]):(.*)$', 'tokens', 'once');
        if isempty(tok), return; end    % mainframe command: built-in *IDN? reply
        key = tok{1};
        body = string(strtrim(tok{2}));
        if startsWith(body, "SK ")
            want = str2double(extractAfter(body, "SK "));
            if isnan(want)
                s = "ERROR 11";
            elseif want > opt.limitDeg
                s = "ERROR 2";
            elseif want < -opt.limitDeg
                s = "ERROR 3";
            else
                if ~opt.frozen, tgt(key) = want; end
                s = ack();
            end
        elseif startsWith(body, "SPEED ")
            arg = extractAfter(body, "SPEED ");
            v = str2double(arg);
            if isnan(v) || v < 0 || v > 100 || contains(arg, "e")
                s = "ERROR 11";
            else
                s = ack();
            end
        elseif body == "ST"
            tgt(key) = cur(key);
            s = ack();
        elseif body == "*OPC?"
            s = string(double(cur(key) == tgt(key)));
        elseif body == "DIR?"
            s = compose("%+d", sign(tgt(key) - cur(key)));
            if s == "+0", s = "0"; end
        elseif body == "CP?"
            cur(key) = cur(key) + max(-opt.stepDeg, min(opt.stepDeg, tgt(key) - cur(key)));
            s = compose("%.1f", cur(key)) + opt.units;
        else
            s = "ERROR 1";
        end
    end

    function s = ack()
        if opt.acks, s = "OK"; else, s = ""; end
    end
end

function sim = simAxes_(opt)
    % Simulated EMCenter. Each CP? poll moves an axis stepDeg toward its
    % target; *OPC? always answers 1 (the misleading behavior); DIR? answers
    % +1 while away from the target. Options: dropFirstTowerMove,
    % towerStuckAt, garbageReplies.
    if ~isfield(opt, 'dropFirstTowerMove'), opt.dropFirstTowerMove = false; end
    if ~isfield(opt, 'towerStuckAt'),       opt.towerStuckAt = NaN;         end
    if ~isfield(opt, 'garbageReplies'),     opt.garbageReplies = false;     end

    state = containers.Map({'A', 'B'}, {0, 0});
    t = SimTransport();
    t.ResponseFcn = @respond;
    sim.transport = t;
    sim.theta = @() state('A');
    sim.phi   = @() state('B');
    sim.log   = @() t.CommandLog;

    function tgt = target(key)
        % Where the axis is heading: its last SK in the command log (the
        % first tower SK is ignored when simulating a dropped move), or
        % where it is stuck.
        sks = t.CommandLog(startsWith(t.CommandLog, "1" + key + ":SK "));
        if key == 'B' && opt.dropFirstTowerMove, sks = sks(2:end); end
        tgt = 0;
        if ~isempty(sks), tgt = str2double(extractAfter(sks(end), "SK ")); end
        if key == 'B' && isfinite(opt.towerStuckAt), tgt = opt.towerStuckAt; end
    end

    function s = respond(cmd)
        cmd = string(cmd);
        s = "";
        key = 'A';  if startsWith(cmd, "1B"), key = 'B'; end
        if endsWith(cmd, "*OPC?"), s = "1"; return; end
        if endsWith(cmd, "DIR?")
            if opt.garbageReplies, s = "??"; return; end
            s = string(double(abs(state(key) - target(key)) > 0.5));
            return;
        end
        if endsWith(cmd, "CP?")
            cur = state(key);
            state(key) = cur + max(-opt.stepDeg, min(opt.stepDeg, target(key) - cur));
            if opt.garbageReplies, s = "ERR"; return; end
            s = string(state(key));
        end
    end
end
