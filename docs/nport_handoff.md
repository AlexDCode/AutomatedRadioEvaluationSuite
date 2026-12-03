[] ARES N-Port / 4-Port VNA Measurement — Handoff & Current State

*Last updated: 2026-07-11. Covers the design, everything implemented so far,
the chamber-validation findings, and the remaining work split into backend
(`.m` files) and frontend (App Designer / `ARES.mlapp`).*

Related docs: [nport_app_designer_checklist.md](nport_app_designer_checklist.md)
(UI wiring), [nport_vna_design.md](nport_vna_design.md) (original plan),
`Downloads/ARES_nport_overview.md` (plain-language explainer).

---

## 0. TL;DR

- **Goal:** generalize ARES antenna measurements from a hardwired 2-port
  (S11/S21/S22) flow to arbitrary **n-port / 4-port** setups where the user
  labels each VNA port, so you can measure multi-port antennas (e.g. a
  topological leaky-wave antenna), multiple reference antennas, gain,
  insertion loss, return loss, **non-reciprocity ("self-circulation")**, and
  radiation efficiency.
- **Status:** the entire backend is implemented and **verified headlessly on a
  simulated VNA** (both Keysight and Copper Mountain dialects). It has been run
  **on real hardware in the anechoic chamber** (Copper Mountain CMT808U) as a
  2-port validation — connection, measurement, plotting, and format all worked;
  several field bugs were found and fixed.
- **What's left:** mostly frontend polish + a few backend refinements, and the
  actual 3-port leaky-wave science run. See §7 and §8.

---

## 1. The measurement model

Each **used VNA port has two independent labels**:

| Label | Values | Determines |
|---|---|---|
| **Direction** | Transmitter / Receiver / Unused | which S-parameters to measure: for a transmitter `t` and receiver `r`, the transmission is `S(r,t)` |
| **Role** | AUT / Reference | which paths yield an absolute gain (a Tx→Rx path crossing the AUT↔Reference boundary) |

A **Reference** port optionally carries a known-gain file (+ column). Reference
gain is **optional** — without it you still get insertion loss / return loss /
reciprocity / efficiency, just no absolute gain.

**Derived quantities and their formulas** (from the complex `S(r,t)`):

- **Insertion Loss (dB/deg)** — every Tx→Rx path: `20·log10|S(r,t)|`, `∠S(r,t)`.
- **Return Loss (dB/deg)** — every used port: `20·log10|S(i,i)|`, `∠S(i,i)`.
- **Gain (dBi)** — only for a Tx→Rx path crossing AUT↔Reference, comparison
  method: `Gain = |S|dB − FSPL(f, spacing) − Gain_ref(f)`, where
  `FSPL = 20·log10(λ/(4π·d))` and `Gain_ref` is interpolated (`pchip`, no
  extrapolation) from the reference file.
- **Reciprocity Mag/Phase Delta** — per Tx/Rx pair: `20log10|S(r,t)| −
  20log10|S(t,r)|` and `∠S(r,t) − ∠S(t,r)` wrapped to ±180°. A consistent
  one-sided delta across frequency is the self-circulation signature.
- **Radiation Efficiency** — per AUT transmitter `t`:
  `η = 1 − Σ_(j∈AUT ports) |S(j,t)|²` (reduces to `1 − |S11|² − |S21|²`).

---

## 2. Architecture & data flow

```
Measurement button ─► runAntennaMeasurement(app)
   │  builds AntennaMeasurementConfig.fromApp(app) ─► PortMap (+ reference gain merged)
   │  isLegacyTwoPort? ── yes ─► original 2-port code (unchanged, bit-identical)
   │                     └─ no ─► runNPortAntennaMeasurement(app, cfg)
   │                               for each angle:
   │                                 VNAInstCtrl.measureComplexByName(sparamsNeeded)
   │                                 computeNPortQuantities(...)   (the tested math core)
   │                                 appendNPortRows(...)          (into long/tidy table)
   │                               saveData(...) ─► two-header wide file
   │                               loadData(...) ─► melts back to long ─► app.Antenna_Data
   │                               updateNPortPlotDropdowns + plotNPortAntenna
   ▼
Plot tab: NPortPlot (quantity dropdown) + legacy 2D/3D radiation plots (via antennaPlotData pivot)
```

**Design principle:** the internal representation is always the **long/tidy**
table; the compute pipeline never sees the wide save format. Only save/load
convert. This localizes format and instrument concerns and keeps the math
testable in isolation.

**This all rests on the earlier OOP instrument rewrite** (`ITransport` /
`SimTransport` / `SCPIInstrument` / `VNAInstCtrl` / command-dialect JSONs). The
transport seam is what allowed the whole n-port pipeline to be validated against
a *simulated* 4-port VNA with zero bench time.

---

## 3. Data format

- **Internal / in-app:** long/tidy table — columns `Theta (deg), Phi (deg),
  Frequency (MHz), Driven Port, Receive Port, S-Parameter, Quantity, Value`
  (one row per quantity).
- **On disk (new, PI-requested):** compact **two-header-row wide** CSV — row 1 =
  S-parameter name, row 2 = quantity + units, one row per (Theta, Phi,
  Frequency) point, each `(S-parameter, quantity)` a column (~8–9× fewer rows).
  Example: `Downloads/7-10-2-results_TWO-HEADER-WIDE.csv`.
- **Backward compatible:** old long single-header files and legacy 2-port wide
  files still load (they're not detected as the new format).

---

## 4. Instrument support

- **Dialect is chosen per instrument by model lookup** (`aresConnectInstrument`
  reads the model from the instrument DB by address, loads
  `CommandSets/<Model>.json`). **Not hardcoded to the PNA-L.**
- **Keysight PNA-L (N5232B):** default dialect; trace enumeration via the
  extended catalog `CALC:PAR:CAT:EXT?`.
- **Copper Mountain (CMT808U):** `CommandSets/CMT808U.json`. Trace enumeration is
  **dialect-aware** — it uses per-trace `CALC1:PAR<k>:DEF?` (added as
  `trace_param?`) instead of the Keysight catalog. Connect via the Copper
  Mountain row (`TCPIP0::127.0.0.1::5025::SOCKET`) with the S4VNA socket server
  running.
- **Operator sets up + calibrates the traces on the VNA**; ARES reads them and
  errors *by name* if a needed `Sij` is missing. Optional (off by default,
  hardware-unverified) `AutoCreate` can define them via SCPI.

---

## 5. What's implemented & verified (backend)

All under `src/support/`. Verified: `checkcode` clean; sim tests
`InstrumentControl/tests/sim/test_PortMap.m` and `test_nport.m` pass (headless,
Keysight + Copper Mountain sim).

**New files**
- `InstrumentControl/PortMap.m` — the port/direction/role model + validation +
  JSON + derived `paths()/reciprocityPairs()/sparamsNeeded()`.
- `InstrumentControl/CommandSets/CMT808U.json` — Copper Mountain dialect (+ `trace_param?`).
- `AntennaFunctions/computePathGains.m`, `calculateReciprocity.m`,
  `calculateRadiationEfficiency.m`, `computeNPortQuantities.m`,
  `appendNPortRows.m`, `createNPortResultsTable.m`,
  `runNPortAntennaMeasurement.m`, `plotNPortAntenna.m`,
  `updateNPortPlotDropdowns.m`.
- `SupportFunctions/getSParam.m`, `readReferenceGainFile.m`,
  `selectNPortSeries.m`, `nportToWideAntenna.m`, `antennaPlotData.m`,
  `nportLongToWide.m`, `nportReadWide.m`, `isNPortWideFile.m`.

**Modified files**
- `InstrumentControl/VNAInstCtrl.m` — `measureComplexByName` (named complex read,
  dialect-aware enumeration).
- `InstrumentControl/AntennaMeasurementConfig.m` — `PortMapping` property,
  `fromApp` reads `PortMapTable` + merges the reference gain from the existing
  upload (`attachReferenceGain_`).
- `AntennaFunctions/measureAntennaGain.m` — `pchip` + no extrapolation (out-of-band
  → NaN) + spacing guard.
- `AntennaFunctions/runAntennaMeasurement.m` — dispatch to the n-port path.
- `AntennaFunctions/plotAntenna2DRadiationPattern.m`,
  `plotAntenna3DRadiationPattern.m` — read via `antennaPlotData(app)` so they
  render n-port data (pivot; falls back to insertion loss when no gain).
- `SupportFunctions/processAntennaData.m` — detects n-port long format.
- `SupportFunctions/saveData.m`, `loadData.m` — two-header wide save/load.
- `InstrumentControl/SCPIInstrument.m` — (already had `hasCommand`, used by the
  dialect-aware enumeration).

---

## 6. Field validation status (anechoic chamber)

**2026-07-10 / 07-11, Copper Mountain CMT808U, 2-port validation runs:**
- ✅ Connection succeeded; results plotted in `NPortPlot`; quantity dropdown
  switching worked.
- Bugs found and fixed: garbage gain (spline extrapolation of the reference
  outside its band → now `pchip`+NaN); "test won't start without a reference"
  (reference gain now optional); legacy 2D/3D plots blank on n-port data (pivot
  via `antennaPlotData`); still blank when no reference (fall back to insertion
  loss = relative pattern); adopted the two-header wide save format.
- ⚠️ Measurement quality flag: boresight coupling was ~**−90 dB** — the antennas
  were barely coupled (spacing / alignment / polarization / band). Get a proper
  coupled setup before trusting magnitudes.
- Note: these runs used only ports 1–2. The self-circulation science needs the
  full 3-port setup (AUT on 1–2, reference horn on 3).

---

## 7. What's next — BACKEND (Claude / `.m` files)

Priority order:

1. **Relabel the pattern axis when there is no reference.** The 2D/3D plots and
   `nportToWideAntenna` currently label insertion-loss patterns as "Gain (dBi)".
   Change the plot titles/ylabels to "Relative Pattern (dB)" (or similar) when
   the pivot fell back to insertion loss. Small, removes ambiguity.
2. **Reference gain column selection (backend half).** `attachReferenceGain_`
   already reads `app.NPortReferenceGainColumn.Value` if present;
   `readReferenceGainFile` already returns the column list. Mostly frontend
   (§8), but confirm the end-to-end path and add a sim test.
3. **Legacy ↔ n-port format interop.** Add a WIDE→long converter for *legacy*
   2-port wide files and/or unify the loaders so any historical file flows into
   both the legacy and n-port plot paths. (Task chip filed.)
4. **Header wording / schema polish.** Efficiency columns are named `Port<n>`
   (no S-parameter) — confirm with PI (could be `Tx<n>`/`AUT`). Consider whether
   Driven/Receive port should also be recoverable for exotic labels.
5. **Per-path spacing.** `setupSpacing` is a single global distance
   (`app.AntennaCurrentSpacing.Value`). If reference and AUT sit at different
   ranges, gain needs per-path spacing.
6. **Multiple reference antennas.** Current design applies one uploaded gain
   file to *all* reference ports. Support distinct files per reference port when
   needed.
7. **AutoCreate SCPI hardware validation.** The opt-in trace-creation SCPI
   (`CALC:PAR:DEF:EXT`, `DISP:WIND:TRAC:FEED`, Copper Mountain equivalents) is
   sim-only. Validate on the bench before enabling by default.
8. **`runNPortAntennaMeasurement` hardware hardening.** The compute core is
   sim-tested; the orchestrator's app/positioner glue got its first real runs in
   the chamber. Keep an eye on save-dialog / positioner / cancel paths.

---

## 8. What's next — FRONTEND (App Designer / `ARES.mlapp`)

Only editable in MATLAB App Designer (binary file). See
[nport_app_designer_checklist.md](nport_app_designer_checklist.md) for exact
component names + one-line callbacks. Contract: components are looked up by name;
a wrong/absent name silently no-ops (safe).

**Done (in the chamber build):**
- "More" panel on the VNA tab with the `PortMapTable` uitable (Port / Direction /
  Role dropdowns), revealed by a toggle button.
- `PortMapTable` populated in a callback (`PortMap(N).toPortRows()`, categorical
  columns render as in-cell dropdowns).
- Reference upload reuses the existing **Load Reference Gain File** button (no
  new component — backend reads `app.ReferenceGainFilePath`).
- Plot tab: `NPortPlot` axes + `NPortQuantityDropDown` (with the
  `plotNPortAntenna(app)` callback). Verified working.
- Path fix: `startupFcn` adds the repo tree robustly
  (`addpath(genpath(fileparts(which(class(app)))))`).

**Remaining / optional:**
1. **`NPortReferenceGainColumn` dropdown** — let the user pick which gain column
   of the reference file to use (default is `Gain (dBi)`). Populate its `Items`
   from `readReferenceGainFile(app.ReferenceGainFilePath)` in the reference-upload
   callback; the backend already consumes it. *(Future feature #1.)*
2. **`NPortSParameterDropDown`** — choose which gain path's pattern to show in
   the 2D/3D radiation plots when there are multiple (e.g. leaky-wave S31/S32).
   `antennaPlotData`/`nportToWideAntenna` already read it if present.
3. **`PortMapAutoCreateTraces` checkbox** (optional) — only after the AutoCreate
   SCPI is bench-validated.
4. **3-port usage** — for the actual science, configure port 3 as
   `Receiver` / `Reference` with the horn's gain file, and set up the full trace
   set + calibration on the VNA.
5. **Load-a-saved-file refresh** — in the "load antenna data" callback, after
   `loadData(...)`, also call `updateNPortPlotDropdowns(app); plotNPortAntenna(app);`
   (no-ops for legacy data).

---

## 9. Known issues / caveats

- Insertion-loss fallback patterns are still **labeled "Gain (dBi)"** on the axes
  (backend TODO #1).
- Old `7-10*.csv` results carry **garbage gain** from before the `pchip` fix;
  they reload/plot but show ~−50000. Fresh runs are correct/NaN.
- Absolute gain: n-port has no separate absolute-gain quantity; the pivot fills
  both `GaindBi` and `AbsoluteGaindBi` with the pattern so either toggle renders.
- The AUT/Reference gain math trusts a **full n-port calibration**; `Sij` vs
  `Sji` reciprocity must sit above the cal's residual floor to be real (validate
  with a known-reciprocal control first).

---

## 10. Testing

Run headless (no hardware) from `src/support`:

```
matlab -batch "addpath(genpath(pwd)); run('InstrumentControl/tests/sim/test_PortMap.m'); run('InstrumentControl/tests/sim/test_nport.m')"
```

`test_nport.m` covers the VNA named-complex read (Keysight + Copper Mountain
sim), gain/reciprocity/efficiency math with known values, the long→wide→long
round trip, the legacy-plot pivot, and dispatch. `test_PortMap.m` covers the port
model, validation, and serialization. Both print `PASS` lines and throw on the
first failure. `checkcode` is expected clean on all n-port files.

**Recommended validation sequence in the chamber** (before trusting the science):
known components (acquisition) → known-reciprocal control (non-reciprocity
floor) → known-gain horns (gain) → the topological antenna.

---

## 11. Quick reference — key files

| Concern | File(s) |
|---|---|
| Port model | `InstrumentControl/PortMap.m` |
| Config / app snapshot | `InstrumentControl/AntennaMeasurementConfig.m` |
| VNA read | `InstrumentControl/VNAInstCtrl.m` (+ `CommandSets/*.json`) |
| Metrics | `AntennaFunctions/compute*.m`, `calculate*.m`, `measureAntennaGain.m` |
| Results / format | `AntennaFunctions/*NPort*.m`, `SupportFunctions/nport*.m`, `saveData.m`, `loadData.m` |
| Orchestration | `AntennaFunctions/runNPortAntennaMeasurement.m`, `runAntennaMeasurement.m` |
| Plotting | `AntennaFunctions/plotNPortAntenna.m`, `plotAntenna2D/3DRadiationPattern.m`, `SupportFunctions/antennaPlotData.m`, `nportToWideAntenna.m`, `selectNPortSeries.m` |
| Tests | `InstrumentControl/tests/sim/test_PortMap.m`, `test_nport.m` |
