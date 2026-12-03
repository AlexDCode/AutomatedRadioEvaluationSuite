# Instrument Factory

---

## AntennaMeasurementConfig.m
`Path: src\support\InstrumentControl\AntennaMeasurementConfig.m`

**Description:**

AntennaMeasurementConfig Snapshot + validation object for antenna measurement settings. Captures the dozens of individual ARES UI inputs as one plain data object so measurement code consumes a config instead of UI handles, and validation rules live (and are testable) in one place. A config serializes to JSON, so settings can be saved alongside the measurement data and reloaded later to repeat or modify an experiment.

**Conventions**

- Frequencies in consistent units across start/end (ARES uses MHz)
- Angles in degrees; Theta = turntable, Phi = tower
- Modes are "Sweep" or "Single"

**Usage**

From an app callback:

```matlab
cfg = AntennaMeasurementConfig.fromApp(app);
if ~cfg.validate(app.UIFigure), return; end
runAntennaMeasurementOO(app, cfg, ...);
cfg.saveToJSON("run42_config.json");       % alongside the results
cfg = AntennaMeasurementConfig.loadFromJSON("run42_config.json");
```

---

## AntennaPositioner.m
`Path: src\support\InstrumentControl\AntennaPositioner.m`

**Description:**

AntennaPositioner Wrapper for the ETS-Lindgren EMCenter dual-axis antenna positioner (turntable = theta, tower = phi) used in ARES antenna measurements. Hides axis naming ("1A"/"1B") and command formatting from measurement code, which then reads as physical intent: pos.setSpeeds(tableSpeed, towerSpeed); pos.moveTo(theta, phi); pos.waitUntilStill();

**Notes**

- waitUntilStill accepts a CancelFcn so an operator can stop a sweep from the progress dialog. The wait loop polls that function and stops both axes if it returns true.
- waitUntilStill does not trust *OPC? alone. An axis counts as done only when *OPC? = 1, DIR? says it is not moving, and CP? is within PositionToleranceDeg of the commanded angle, on two polls in a row. (Chamber data showed measurements taken while the tower was still turning when only *OPC? was checked.)
- The EMCenter answers EVERY command with one line: a query with its value, an action command (SK, SPEED, ST) with "OK", or "ERROR n" if it refused. This class therefore talks to it strictly one command at a time: write a command, read its one reply, then send the next. Measured on the chamber's EMCenter (firmware 3.3.16, 2026-11-13): * Each exchange takes 10 to 110 ms and is always answered. * A reply left unread goes wrong in two ways. If the next command follows within a few ms the old reply is read in its place (*OPC? is handed the "OK" from a seek, and so on), which is what froze the 2026-11 run. If it follows later, the old reply is thrown away. * Sending the mainframe's *IDN? while a card reply is unread loses one of the two. Never mix them without reading between. * Replies are shared between programs: a second connection can be handed this one's replies. Only one program should talk to the EMCenter at a time. A refused command is reported, and a reply that cannot belong to its query is dealt with by reading the link empty and asking again.
- A move the operator starts by hand (the app's Move to Angle buttons) uses waitForAxis instead: one axis, no re-send, and stopping short is not an error, so the Stop button (stopTable / stopTower) ends the wait instead of fighting it.
- AntennaPositioner.trace(true) prints every command and reply, to check the conversation with the controller in the chamber.
- The underlying EMCenter object must expose write() and read(), meaning it is a SCPIInstrument or a subclass. Because SCPIInstrument is transport-backed, this positioner is simulatable without changes.

---

## EmCenterSlider.m
`Path: src\support\InstrumentControl\EmCenterSlider.m`

**Description:**

EmCenterSlider Driver for the ETS-Lindgren EMCenter linear slider axis controller (raw TCP, default 192.168.0.100:1206). Manages a persistent connection so the slider is connected once at app startup and reused for every move — no reconnect churn per call.

**Behavior**

- Transport-backed. I/O goes through TcpTransport, so the slider is simulatable by injecting a SimTransport ("Transport" name-value).
- Move timeout. Blocking moves abort with AXIS:STOP and a clear error after TimeoutSec, default 120 s, since a full-rail move at the slowest preset takes about 90 s.
- Fault checking. home() checks AXIS:ERR? before and after the procedure, and getError() translates fault codes to readable text.
- Homing. The wait loop polls *OPC? and sends nothing else, because sending AXIS:ZERO mid-home corrupts the position reference.
- Position tolerance. "Already at target" uses a 0.5 cm tolerance rather than exact float equality.
- Cleanup. disconnect() releases the socket through the transport.

**Coordinate frames**

- Device:   centimeters along the rail, as reported by AXIS:CP?. Physical: meters in the chamber frame, physical_m = DirectionSign*(device_cm/100) + Offset_m Offset_m defaults to 0.8062 m (Purdue chamber geometry, formerly hard-coded in ARES.mlapp).

**Usage**

```matlab
s = EmCenterSlider("192.168.0.100", 1206, 1);
s.setSpeedPreset(4);
s.moveTo(120);                      % device cm, blocks until done
p = s.getPhysicalPosition_m();
s.disconnect();
```

**Simulation**

- t = SimTransport(); t.setResponse("AXIS1:LL?", "0"); t.setResponse("AXIS1:UL?", "200"); s = EmCenterSlider("sim", 0, 1, "Transport", t);

---

## HandleTransport.m
`Path: src\support\InstrumentControl\HandleTransport.m`

**Description:**

HandleTransport ITransport implementation that wraps an ALREADY-OPEN instrument handle (a visadev or tcpclient) that is owned by someone else — typically the ARES app, which stores raw handles in app.VNA, app.EMCenter, etc. It lets a measurement function wrap a handle the app already holds (via aresInstrument) and call high-level driver methods on it, while the app keeps owning and closing the underlying handle exactly as before.

**Notes**

- This transport does not own the handle. open() and close() are no-ops, so wrapping or unwrapping never opens or closes the app's connection. Whatever created the handle stays responsible for its lifetime.

**Usage**

Normally reached through aresInstrument rather than constructed here:

```matlab
t   = HandleTransport(app.VNA);     % app.VNA is a live visadev
vna = VNAInstCtrl("auto","auto","wrapped","Transport",t);
vna.connect();                      % open() is a no-op; just *IDN?
```

---

## HardwareLinkedSlider.m
`Path: src\support\InstrumentControl\HardwareLinkedSlider.m`

**Description:**

HardwareLinkedSlider UI slider subclass directly linked to a hardware linear slider (EmCenterSlider). Dragging the GUI control commands the physical hardware to the same position, keeping the "UI -> hardware" binding in one reusable class instead of per-callback glue in the App.

**Behavior**

- A hardware failure during the move, whether a fault, a timeout or an out-of-range target, does not kill the app. The error is caught, the control reverts to its previous value, and the failure is reported through uialert.
- The control is disabled while a blocking move is in flight, so the user cannot queue conflicting motion commands.

**Usage**

At app startup:

```matlab
app.SliderHW = EmCenterSlider("192.168.0.100", 1206, 1);
[ll, ul] = app.SliderHW.getLimits();
app.DistanceSlider = HardwareLinkedSlider( ...
'Parent', app.UIFigure, ...
'Limits', [ll, ul], ...
'Value',  app.SliderHW.getPosition());
app.DistanceSlider.Hardware = app.SliderHW;
Units are device centimeters by default (set Limits/Value accordingly).
```

---

## ITransport.m
`Path: src\support\InstrumentControl\ITransport.m`

**Description:**

ITransport Abstract transport interface for all ARES instrument I/O. This is the seam that separates "what command to send" (driver classes) from "how bytes move" (VISA, raw TCP, or simulation). Every driver is written against this interface rather than against visadev or tcpclient directly, so any instrument can be backed by: VisaTransport - real hardware over VISA (GPIB / LAN / USB) TcpTransport  - real hardware over a raw TCP socket (EMCenter slider) SimTransport  - no hardware at all; scripted or synthetic responses Swapping a transport requires no changes to driver or measurement code, which makes simulation another transport rather than a special case inside every method.

**Contract**

- Every concrete transport must implement:
- open()                  - establish the link (idempotent)
- close()                 - release the link and the underlying handle
- writeLine(cmd)          - send one terminated ASCII command
- s = readLine()          - read one terminated ASCII response (trimmed)
- d = readBinaryBlock(t)  - read an IEEE 488.2 definite-length binary block (equivalent of readbinblock); required for VNA / signal-analyzer trace transfers
- flush()                 - discard any unread input
- tf = isOpen()           - true if the link is currently usable

**Provided methods**

- Built on the contract above, available to every transport:
- s = writeRead(cmd)      - writeLine followed by readLine

---

## InstrumentFactory.m
`Path: src\support\InstrumentControl\InstrumentFactory.m`

**Description:**

InstrumentFactory Data-driven construction of instrument controllers from the ARES instrument database (instrumentAddresses.csv), so that supporting new hardware is primarily a data-entry task.

**CSV schema**

- Description, Address, Type[, Class]
- Description - human-readable "Manufacturer Model" (e.g. "Keysight Technologies N5232B"). The model is taken as the last whitespace-separated token, which also selects the CommandSets/<Model>.json dialect file.
- Address     - VISA resource or "TCPIP::host::port::SOCKET" string.
- Type        - functional type label: VNA, PSU, Generator, Analyzer, Chamber, Slider. If absent/empty it is inferred from the Description (SCPIInstrument.guessTypeFromModelOrRole).
- Class       - controller class to instantiate. If absent/empty it is derived from Type via classForType(). Adding a new instrument then takes no MATLAB code changes: 1. one row in instrumentAddresses.csv 2. one JSON file in CommandSets/, only if its SCPI dialect differs

**Usage**

At app startup:

```matlab
tbl = InstrumentFactory.readDatabase("instrumentAddresses.csv");
vna = InstrumentFactory.createFromRow(tbl(contains(tbl.Description,"N5232B"),:));
vna.connect();
Everything at once, simulated (headless dev / regression tests):
instruments = InstrumentFactory.createAll(csvPath, "Simulate", true);
```

---

## PSUInstCtrl.m
`Path: src\support\InstrumentControl\PSUInstCtrl.m`

**Description:**

PSUInstCtrl Driver for the DC power supplies used in ARES power-amplifier measurements (Keysight E36233A, dual-channel).

**Dialect**

- The registered defaults are the :APPLy and :MEAS:SCAL:* forms, which are the ones validated against the E36233A on hardware. Supplies that expect a different syntax, such as the "VOLT <V>,(@ch)" and "MEAS:VOLT? (@ch)" forms, can be re-dialected through CommandSets/<Model>.json without touching this class.

**Safety**

- PA devices are sequenced gate-before-drain on enable and drain-before-gate on disable (so the FET is never drained without its gate bias). That ordering logic lives in the measurement layer (enablePSUChannels), which knows the gate/drain role of each logical channel; this driver deliberately exposes only per-supply primitives.

**Usage**

```matlab
psu = PSUInstCtrl("Keysight", "E36233A", addr);
psu.connect();
psu.apply(1, 28.0, 2.0);          % CH1: 28 V, 2 A limit
psu.setOutputState([1 2], true);  % both channels on
v = psu.measureVoltage(1);
i = psu.measureCurrent(1);
psu.setOutputState([1 2], false);
psu.disconnect();
```

---

## PortMap.m
`Path: src\support\InstrumentControl\PortMap.m`

**Description:**

PortMap Describes how VNA ports are used in an antenna measurement so the measurement code can derive which S-parameters to read and how to interpret them. Each used port has TWO independent attributes: Direction : Transmitter | Receiver | Either -- who drives, who measures. Determines which transmissions are captured: for a transmitter t and receiver r the path is S(r,t). An Either port takes whatever direction its partner needs (it receives from a Transmitter and drives a Receiver); between two Either ports the AUT drives. See links_(). Role      : AUT | Reference          -- the antenna's job in the test. A Reference has a known gain (a gain file + column); the AUT is the antenna being characterized. A port that is neither (Direction "Unused") is not in the measurement. WHY BOTH: Direction is what makes the map useful for general transmission testing (measure any Tx->Rx you like). Role is what turns a path into an absolute gain: a Tx->Rx path that crosses the AUT<->Reference boundary is a gain measurement (the AUT's gain via the reference); other paths are just transmissions (insertion loss).

**Derived quantities**

- paths()          - every Transmitter -> Receiver path, flagged with whether it is a gain path and which end is which.
- reciprocityPairs() - S(r,t) vs S(t,r) per Tx/Rx pair (non-reciprocity).
- sparamsNeeded()  - self terms + both directions of every Tx<->Rx pair.

**Usage**

leaky-wave AUT on ports 1-2, reference horn on port 3:

```matlab
pm = PortMap(4);
pm.setPort(1, "Transmitter", "AUT");
pm.setPort(2, "Receiver",    "AUT");
pm.setPort(3, "Receiver",    "Reference", "horn_cal.csv", "Gain (dBi)");
```

---

## SCPIInstrument.m
`Path: src\support\InstrumentControl\SCPIInstrument.m`

**Description:**

SCPIInstrument Base class for all ARES SCPI instruments. It owns the command registry, the transport, and the shared connect/query/error handling that every driver builds on.

**Behavior**

- Transport seam. I/O goes through an ITransport (VisaTransport, TcpTransport, or SimTransport) instead of a hardwired visadev, so simulation is another transport rather than an if-Simulate branch in every method.
- Binary-block transfers. The command registry and the scpi() dispatcher understand `read: "binblock:double"` specs, and queryBinary() exposes raw binary reads. These are required for VNA and signal-analyzer trace transfers.
- JSON command dialects. On construction the class auto-loads CommandSets/<Model>.json, next to this file, if it exists. Adding support for a new instrument model is therefore a data-entry task: drop in a JSON file, with no class edits.
- Compatibility shims. writeline(obj,cmd), readline(obj), writeread(obj,cmd), readbinblock(obj,type) and flush(obj) are provided as methods. MATLAB dispatches function-call syntax to methods, so a helper written as writeline(app.VNA, 'SENS1:SWE:MODE SING') keeps working when app.VNA becomes a driver object.
- Disconnect releases the connection through the transport, rather than leaking it.

**Usage**

```matlab
vna = VNAInstCtrl("Keysight", "N5232B", "TCPIP0::...::inst0::INSTR");
vna.connect();
[sdB, sPh, f] = vna.measureSParameters(1);
vna.disconnect();
```

**Simulation**

- vna = VNAInstCtrl("Keysight", "N5232B", "SIM", "Simulate", true); vna.connect();          % no hardware touched; SimTransport underneath

---

## SignalAnalyzerInstCtrl.m
`Path: src\support\InstrumentControl\SignalAnalyzerInstCtrl.m`

**Description:**

SignalAnalyzerInstCtrl Driver for the signal/spectrum analyzers used in ARES power-amplifier measurements (Keysight N9000B CXA). ARES uses one as the output analyzer and, in "In-Situ Couplers" calibration mode, a second as the input analyzer. It owns the analyzer SCPI used by the PA measurement path: single-shot acquisition, frequency-axis reconstruction from center, span and points, and binary-block trace fetches.

**Usage**

```matlab
sa = SignalAnalyzerInstCtrl("Keysight", "N9000B", addr);
sa.connect();
sa.setCenterFrequency(3.5e9);
p = sa.measurePowerAt(3.5e9);     % dBm at the carrier
sa.disconnect();
```

---

## SignalGeneratorInstCtrl.m
`Path: src\support\InstrumentControl\SignalGeneratorInstCtrl.m`

**Description:**

SignalGeneratorInstCtrl Driver for the RF signal generators used in ARES power-amplifier measurements (Rohde & Schwarz SMW200A, and HP/Agilent E4433B for GPIB setups). It owns the generator SCPI used by the PA measurement path: CW power and frequency, RF output enable, and the digital-modulation (ARB) bring-up sequence.

**Safety**

- safeShutdown() applies the safe state used before and after every PA sweep and in every error path: power to -135 dBm and RF output off. Keeping it as one named method means no error handler can forget half of the sequence.

**Usage**

```matlab
sg = SignalGeneratorInstCtrl("Rohde & Schwarz", "SMW200A", addr);
sg.connect();
sg.setFrequencyCW(3.5e9);
sg.setPower(-10);
sg.setOutputState(true);
... sweep ...
sg.safeShutdown();
sg.disconnect();
```

---

## SimTransport.m
`Path: src\support\InstrumentControl\SimTransport.m`

**Description:**

SimTransport ITransport implementation with no hardware behind it, used to test and debug measurement code without a bench. Responses are behavioral rather than fixed, so real ARES code paths run to completion headless: 1. Every command written is appended to CommandLog. A measurement can be run against SimTransport and the generated SCPI sequence diffed against a known-good log captured from real hardware. 2. Responses are resolved in priority order: a. ResponseMap  - exact-match table you preload for the device (e.g. "AXIS1:LL?" -> "0", "AXIS1:UL?" -> "200") b. ResponseFcn  - your function handle f(cmd) -> string, for dynamic behavior (moving positions, sweeps) c. Built-in heuristics - *IDN? -> IdnString, *OPC? -> "1", SYST:ERR? -> '+0,"No error"', any other query -> "0" The defaults are chosen so wait loops terminate and parsers get parseable numbers, letting measurement code run to completion. 3. Binary-block queries (VNA/analyzer traces) are served by BinaryFcn if set, otherwise by zeros(1, DefaultTraceLength). 4. By default a read answers the last command written, so replies can never get out of step. Set QueueReplies = true to queue replies as a real link does (oldest unread reply first). Use it for devices that answer commands the code may forget to read, such as the EMCenter's "OK" after every move.

**Usage**

```matlab
t = SimTransport("IdnString", "Keysight,N5232B,SIM,1.0");
t.setResponse("AXIS1:LL?", "0");
t.BinaryFcn = @(cmd, type) randn(1, 201);   % fake trace data
...
disp(t.CommandLog)                          % audit what was sent
```

---

## TcpTransport.m
`Path: src\support\InstrumentControl\TcpTransport.m`

**Description:**

TcpTransport ITransport implementation backed by a raw tcpclient socket. Used for devices that speak line-oriented ASCII over plain TCP rather than full VISA — in ARES that is the ETS-Lindgren EMCenter linear slider (192.168.0.100:1206, "TCPIP::...::1206::SOCKET" in the instrument CSV). Sharing the transport interface with the VISA instruments gives the EmCenterSlider driver:

- simulation support (back it with a SimTransport instead)
- the same close and cleanup semantics, with no leaked sockets
- uniform error behavior with every other instrument

**Usage**

```matlab
t = TcpTransport("192.168.0.100", 1206);
t.open();
pos = t.writeRead("AXIS1:CP?");
t.close();
Or directly from a VISA-style socket resource string:
t = TcpTransport.fromResource("TCPIP::192.168.0.100::1206::SOCKET");
```

---

## VNAInstCtrl.m
`Path: src\support\InstrumentControl\VNAInstCtrl.m`

**Description:**

VNAInstCtrl Driver for the vector network analyzers used in ARES antenna measurements (Keysight N5232B PNA-L, Agilent E5072A ENA). It owns all VNA SCPI used by the antenna measurement path, including the binary-block trace transfers that carry the S-parameter data.

**Dialect**

- The registered defaults use the Keysight PNA/ENA syntax that ARES runs on hardware. A different VNA model can re-dialect any of them by dropping CommandSets/<Model>.json next to the framework, with no edits to this class.

**Trace layout**

- The default layout expected on the instrument: trace 1: S11 mag   trace 2: S11 phase trace 3: S21 mag   trace 4: S21 phase trace 5: S22 mag   trace 6: S22 phase

**Usage**

```matlab
vna = VNAInstCtrl("Keysight", "N5232B", "TCPIP0::...::inst0::INSTR");
vna.connect();
[sdB, sPhase, freqs] = vna.measureSParameters(smoothingPoints);
vna.setContinuous(true);   % restore live sweeping for the operator
vna.disconnect();
```

---

## VisaTransport.m
`Path: src\support\InstrumentControl\VisaTransport.m`

**Description:**

VisaTransport ITransport implementation backed by a MATLAB visadev object. Used for every VISA-addressable ARES instrument (VNA, signal generator, signal analyzers, PSUs, EMCenter positioner) over GPIB, LAN, or USB. This class owns the visadev handle exclusively. Driver classes never see it, which is what makes drivers transport-agnostic and simulatable.

**Notes**

- Releasing the handle requires dropping the last reference by assigning [], which close() does. Calling `clear obj.Device` instead is a silent no-op: it clears a variable of that name rather than the property, and the connection stays alive as a stale socket.

**Usage**

```matlab
t = VisaTransport("TCPIP0::192.168.1.161::inst0::INSTR");
t.open();
idn = t.writeRead("*IDN?");
t.close();
```

---

## aresConnectInstrument.m
`Path: src\support\InstrumentControl\aresConnectInstrument.m`

**Description:**

aresConnectInstrument Build, connect, and return the object-oriented driver for an ARES instrument, given the app's instrument property name and its VISA/socket resource string. It is the single call the app's connect callback needs: app.(instrumentName) = aresConnectInstrument(instrumentName, instrumentResource); Calls written against the raw handle API (writeline, writeread, readbinblock and flush on app.(name)) keep working, because the returned drivers expose those as methods. New code can use the high-level driver methods instead.

```{admonition} Input Parameters
:class: tip
- instrumentName - app property name: "VNA", "SignalGenerator", "InputSignalAnalyzer", "OutputSignalAnalyzer", "PowerSupplyA", "PowerSupplyB", "EMCenter", "EMSlider"
- resource       - VISA resource or "TCPIP::host::port::SOCKET" string
```

```{admonition} Output Parameters
:class: tip
- inst - connected driver object
```

---

## aresInstrument.m
`Path: src\support\InstrumentControl\aresInstrument.m`

**Description:**

aresInstrument Adapter that returns an object-oriented driver for an ARES instrument, whether the app currently stores it as a RAW handle (visadev/tcpclient) or already as a framework driver object. A measurement function can write: vna = aresInstrument(app.VNA, "VNA"); [sdB, sPh, f] = vna.measureSParameters(smoothing); and it works either way: HandleTransport, leaving the app owning the connection, and returns a VNAInstCtrl. so the call is idempotent. Nothing double-opens or double-closes the underlying connection.

- If app.VNA is a raw visadev, this wraps it in a nonowning
- If app.VNA is already a VNAInstCtrl, this returns it unchanged,

```{admonition} Input Parameters
:class: tip
- handle - a raw visadev/tcpclient OR an existing framework driver
- role   - "VNA" | "PSU" | "Generator" | "Analyzer" | "Chamber" | "Slider" (case-insensitive)
```

```{admonition} Output Parameters
:class: tip
- inst - the matching driver object, connected and ready
```

---

## instrumentDropdownItems.m
`Path: src\support\InstrumentControl\instrumentDropdownItems.m`

**Description:**

INSTRUMENTDROPDOWNITEMS  Dropdown entries for one instrument type. Returns a cellstr suitable for a dropdown's Items property, containing only the instruments whose Type column matches `type` — so the VNA dropdown lists only VNAs, the PSU dropdown only PSUs, etc. This prevents connecting the wrong kind of instrument to a slot (e.g. an EMCenter where a VNA belongs). Each entry is "Description: Address", sorted, with 'NA: None' first (matching the app's existing dropdown format).

```{admonition} Input Parameters
:class: tip
- dataTable - the instrument table read from instrumentAddresses.csv (must have Description and Address columns; Type optional)
- type      - instrument type to keep: "VNA","PSU","Generator", "Analyzer","Chamber","Slider". Pass "" or "all" for every instrument (legacy, unfiltered behavior).
```

```{admonition} Output Parameters
:class: tip
- items - cellstr, e.g. {'NA: None'; 'Keysight Technologies N5232B: TCPIP0::...'}
```

**Usage**

In the app's loadInstrumentAddressestoApp:

```matlab
app.VNADropDown.Items = instrumentDropdownItems(dataTable, "VNA");
```

---

## probe_M9411A.m
`Path: src\support\InstrumentControl\tests\hw\probe_M9411A.m`

**Description:**

probe_M9411A  —  read-only bring-up probe for the Keysight M9411A VXT Answers the questions the M9411A dialect was written against but that could only be settled on the actual instrument: 1. Which X-Apps Mode is the box sitting in, and is SA mode licensed? ARES's PA analyzer path sends :INIT:SAN / :INIT:ACP / :INIT:OBW and reads :SWE:POIN?, none of which exist in BASIC (IQ Analyzer) mode. *RST will not rescue this — it is a Mode Preset, not a Mode change. 2. Does the VXT's parser tolerate the ":SOURce1" / ":OUTPut1" numeric suffix the SMW200A dialect uses? Keysight documents the VXT source as :SOURce / :OUTPut with no suffix, but some parsers accept 1 as equivalent. This decides how severe the pre-migration bug was. 3. What does :SOUR:RAD:ARB:CAT? actually return? The waveform pre-validation planned for configureDigitalModulation has to parse it, and guessing the format is how you ship a broken parser. 4. What sample rate did the loaded waveform's header apply? SAFETY: queries only, with ONE exception — it writes ":OUTPut1:STATe 0", i.e. RF OFF. That is the exact command ARES's safety path used to send, and 0 is the safe direction, so probing it cannot enable RF. Nothing here turns anything on.

**Usage**

```matlab
results = probe_M9411A()                       % address from the ARES DB
results = probe_M9411A("TCPIP0::localhost::hislip5::INSTR")
```

```{admonition} Output Parameters
:class: tip
- results - table of Check / Command / Response / Error / Verdict
```

---

## test_M9411A.m
`Path: src\support\InstrumentControl\tests\sim\test_M9411A.m`

**Description:**

test_M9411A  —  headless checks for the Keysight M9411A VXT dialect The M9411A VXT PXIe Vector Transceiver is one box holding two ARES instruments: an RF source (Generator) and an X-Series analyzer (Analyzer). Both are driven through CommandSets/M9411A.json. The source half is where the dialect actually differs from the ARES defaults: the VXT uses the X-Series internal-source subsystem (:SOURce:..., no "1" suffix) and plays ARB waveform FILES — it has no :SOURce1:RADio:DMODulation:ARB subsystem at all. Sending the SMW200A / E4433B defaults to a VXT produces -113 "Undefined header" and leaves the RF output in whatever state it was already in, so these checks assert the exact bytes the drivers put on the wire. NO hardware. Run with:  test_M9411A Prints PASS lines; throws on the first failed assertion. SCPI verified against: Keysight "X-Series Signal Analyzers Spectrum Analyzer Mode User's & Programmer's Reference" (9018-04666) and "IQ Analyzer Mode User's & Programmer's Reference" (9018-04709), both of which cover M9410A/M9411A/M9415A/M9416A alongside the N9000B.

---

## test_N5247B.m
`Path: src\support\InstrumentControl\tests\sim\test_N5247B.m`

**Description:**

test_N5247B  —  checks for the Keysight PNA-X N5247B dialect The N5247B is a PNA-X (N524xB). Keysight's N52xxB programming help covers N522xB (PNA), N523xB (PNA-L) and N524xB (PNA-X) as ONE command set, so the N5247B speaks the same SCPI as the N5232B PNA-L that ARES already drives. Verified against the help's "Applicable Models" lists for CALCulate:DATA and the CALCulate:PARameter family. That makes CommandSets/N5247B.json a deliberate no-op: it equals both N5232B.json and VNAInstCtrl's built-in defaults. It exists so the model is documented and so any future PNA-X-only divergence has an obvious home. This test pins that equality — if someone edits one PNA dialect and not the other, or changes the class defaults, it fails here rather than on the bench. NO hardware. Run with:  test_N5247B

---

## test_PA_analyzer_dialect.m
`Path: src\support\InstrumentControl\tests\sim\test_PA_analyzer_dialect.m`

**Description:**

test_PA_analyzer_dialect  —  PA analyzer migration equivalence checks Companion to test_PA_generator_dialect.m, for the ~104 raw analyzer writeline/writeread/readbinblock calls that measureCW.m, measureModulated.m and runPAMeasurement.m used to make directly. Every legacy format string is reproduced verbatim below and sprintf'd exactly as the deleted code did, so this compares the driver against the real thing rather than a hand-copied guess. NO hardware. Run with:  test_PA_analyzer_dialect

---

## test_PA_generator_dialect.m
`Path: src\support\InstrumentControl\tests\sim\test_PA_generator_dialect.m`

**Description:**

test_PA_generator_dialect  —  PA generator migration equivalence checks The PA sweep used to drive app.SignalGenerator with 15 hardcoded writeline() calls in Rohde & Schwarz SMW200A dialect. Those are now driver method calls, so CommandSets/<Model>.json governs the wire format and a non-SMW generator (e.g. the Keysight M9411A VXT) works at all. This test is the safety net for that migration. It asserts: 1. For the SMW200A the driver emits BYTE-IDENTICAL SCPI to the strings the measurement code used to build inline. The legacy format strings are reproduced verbatim below and sprintf'd the same way the old code did, so this compares against the real thing rather than against a hand-copied guess. 2. The two intentional deltas are exactly the two documented ones and nothing else has crept in. 3. The same driver calls produce valid VXT SCPI for the M9411A. NO hardware. Run with:  test_PA_generator_dialect Prints PASS lines; throws on the first failed assertion.

---

## test_PSU_slider_dialect.m
`Path: src\support\InstrumentControl\tests\sim\test_PSU_slider_dialect.m`

**Description:**

test_PSU_slider_dialect  —  PSU and slider migration equivalence checks Covers the last two subsystems that drove hardware with raw SCPI: measureCW.m / measureModulated.m their own tcpclient and reimplemented EmCenterSlider's logic Legacy format strings are reproduced verbatim and sprintf'd as the deleted code did. NO hardware. Run with:  test_PSU_slider_dialect

- PSU: setPSUChannels.m, enablePSUChannels.m, and the DC read loops in
- Slider: setLinearSlider.m and homeLinearSlider.m, which each opened

---

## test_PortMap.m
`Path: src\support\InstrumentControl\tests\sim\test_PortMap.m`

**Description:**

test_PortMap  —  headless checks for the n-port PortMap data model Phase 1 of n-port VNA support. Each used port has a Direction (Transmitter/Receiver) AND a Role (AUT/Reference); a Reference carries a gain file+column. Validates the derived S-parameter structure, validation, serialization, and config integration. NO hardware. Run with:  test_PortMap Prints PASS lines; throws on the first failed assertion.

---

## test_error_reporting.m
`Path: src\support\InstrumentControl\tests\sim\test_error_reporting.m`

**Description:**

test_error_reporting  —  checks for SCPIInstrument error-queue reporting SCPI instruments do not object out loud: a command they cannot parse is dropped and a note is filed in a queue nobody reads. ARES had a checkError() method that was never called from anywhere, so every measurement could complete with settings that were silently never applied — the failure mode that hurts most when someone adds a new instrument with an imperfect dialect. The two properties that matter, and that this test pins: 1. SILENT ON A HEALTHY INSTRUMENT. If this ever warns on a working SMW200A / N9000B / E36233A it will be turned off, and then it protects nobody. Checks 1-3. 2. LOUD, SPECIFIC AND NON-FATAL ON A REJECTION. Names the instrument, lists every queued entry, and does NOT throw — an instrument with a stale queue entry must not start failing runs that work today. Checks 4-7. NO hardware. Run with:  test_error_reporting

---

## test_header_and_settings.m
`Path: src\support\InstrumentControl\tests\sim\test_header_and_settings.m`

**Description:**

test_header_and_settings  —  file header, sweep rules, turntable range Checks the results-file metadata header (buildMeasurementHeader -> measurementFileCell -> readMeasurementHeader / readMeasurementTable / nportReadWide), the shared sweep/smoothing rules (start = end and 1-point sweeps), and the turntable ThetaRange conversion. NO hardware. Run with:  test_header_and_settings Prints PASS lines; throws on the first failed assertion.

---

## test_nport.m
`Path: src\support\InstrumentControl\tests\sim\test_nport.m`

**Description:**

test_nport  —  headless checks for the n-port measurement pipeline Track A of n-port VNA support (Transmitter/Receiver model): the VNA complex-by-name read, the reference-gain reader, the gain/reciprocity/ efficiency computations, the long-format results table, and the save/load schema detection. NO hardware. Run with:  test_nport Prints PASS lines; throws on the first failed assertion.

---

## test_plot_series.m
`Path: src\support\InstrumentControl\tests\sim\test_plot_series.m`

**Description:**

test_plot_series  —  which gain patterns the 2D/3D plots can show antennaPlotSeries turns loaded results into the patterns listed in the Plot tab's Gain dropdown: each gain column of a 2-port file, each AUT <-> reference path of an n-port file, or the insertion loss as a relative pattern when there is no gain data. NO hardware. Run with: test_plot_series Prints PASS lines; throws on the first failed assertion.

---

## test_portmap_combinations.m
`Path: src\support\InstrumentControl\tests\sim\test_portmap_combinations.m`

**Description:**

test_portmap_combinations  —  every port assignment on a 4-port VNA Tries all 7^4 = 2401 maps (each port Unused, or Transmitter / Receiver / Either, as AUT or Reference). Every map either fails PortMap.check() with a clear reason, or runs the full per-position pipeline (computeNPortQuantities -> appendNPortRows) without error, reading ONLY the S-parameters sparamsNeeded() asked for. Counts of each derived quantity are checked against the map. NO hardware. Run with: test_portmap_combinations Prints PASS lines; throws on the first failed assertion.

---

## test_positioner_wait.m
`Path: src\support\InstrumentControl\tests\sim\test_positioner_wait.m`

**Description:**

test_positioner_wait  —  the positioner waits for real arrival Chamber data (test2.csv, 2026-11) showed readings taken while the tower was still turning: waitUntilStill trusted *OPC? alone. These checks run AntennaPositioner against a simulated EMCenter whose *OPC? answers 1 immediately, and confirm the wait still holds until DIR?/CP? agree, that a stalled axis is re-sent once and then reported, and that scans are ordered one phi cut at a time. Checks 6-13 run against a simulated EMCenter that queues its replies and answers every move with "OK", as the real one does (the 2026-11-11 chamber run froze because those answers were never read). NO hardware. Run with: test_positioner_wait Prints PASS lines; throws on the first failed assertion.

