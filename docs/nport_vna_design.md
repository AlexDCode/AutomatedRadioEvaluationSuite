# N-Port VNA Antenna Measurement — Implementation Plan

Status: **PLAN — not yet implemented.** To be finalized before any code lands.
Target repo: this repo (`AutomatedRadioEvaluationSuite`), sources under `src/support/`.

## 1. Goal

Generalize ARES antenna measurements from the current hardwired 2-port
(S11/S21/S22) flow to an **n-port** flow where the user assigns each VNA port
to a **role** (AUT or Reference) on the **VNA tab**, and where a single logical
antenna (a "device") may span **multiple ports**.

Driving use case: a **topological leaky-wave antenna (LWA)** that is a 2-port
device (ports 1 & 2) measured against one or more reference horns (ports 3, 4).
The measurement must compute gain for **every AUT-port × reference-port
transmission path** (e.g. S13, S14, S23, S24 and their reverses) and report
**non-reciprocity ("self-circulation")** metrics, because that asymmetry is the
physical quantity of interest.

## 2. Core abstraction: devices own ports

Replace the implicit `{port1=reference, port2=AUT}` assumption with an explicit
map at two levels:

```
port  -> device        (a physical antenna may own several VNA ports)
device -> role         (AUT | Reference | Unused)
```

- **AUT device** "LWA" → ports {1, 2}
- **Reference device** "Horn" → port {3}   (+ optional "Horn2" → {4})
- Legacy 2-port case = degenerate map `{Reference→1, AUT→2}` — must reproduce
  current numbers **bit-for-bit** (regression gate, see §7).

A single-port patch antenna is just a device that owns one port, so nothing
special is needed for the common case.

## 3. Physics

### 3.1 Gain per transmission path (replaces the hardcoded S21)

For each ordered pair (driven port `p`, received port `q`) where one endpoint is
an AUT port and the other a Reference port, the path S-parameter `S_qp` drives a
gain estimate via the existing comparison method:

```
Gain_AUT(path) = |S_qp|_dB  -  FSPL(f, spacing)  -  Gain_reference(f)
```

`measureAntennaGain.m` **already** implements exactly this against a generic
transmission S-parameter — it does not care which ports — so it becomes the
per-path primitive unchanged. The new work is the loop that enumerates paths
from the port map and calls it once per path.

For AUT {1,2}, Reference {3,4} the AUT↔Reference paths are:
`S31 S41 S32 S42` (drive AUT, receive ref) and `S13 S23 S14 S24` (drive ref,
receive AUT).

### 3.2 Non-reciprocity / self-circulation

A reciprocal network has `S_ij = S_ji`. Self-circulation ⇒ `S_ij ≠ S_ji`. Report:

- **AUT-internal** `Δ = |S21|_dB − |S12|_dB` and `∠S21 − ∠S12` — the most direct
  through-path asymmetry of the LWA.
- **Cross-boundary** `|S_qp|_dB − |S_pq|_dB` (and phase) for each AUT/Reference
  pair.
- A circulation signature is a **consistent one-sided Δ across frequency**.

Both directions must therefore be **captured** (both `S_ij` and `S_ji` traces
configured on the VNA) and **compared**.

### 3.3 Radiation efficiency (new derived quantity, multi-port AUT only)

```
eta(f) ≈ 1 − |S11|^2 − |S21|^2      (linear; report as % and/or dB)
```

Only meaningful when the AUT's ports are all measured (multi-port device).

## 4. File-by-file changes

### 4.1 New files (Claude can create — plain `.m`)

| File | Purpose |
|---|---|
| `src/support/InstrumentControl/PortMap.m` | Class encoding port→device→role. Validation (≥1 AUT, ≥1 Reference, ports unique/in range, each Reference has a gain source). `toStruct`/`fromStruct`/JSON. `paths()` enumerator returning the (drivenPort, receivePort, role-pair) list. `reciprocityPairs()` enumerator. |
| `src/support/AntennaFunctions/mapVNATraces.m` | Given `measureAllTraces` output (`freq, data, names`), build a lookup `S(i,j) -> column`; verify every S-parameter the port map needs is present; clear error listing any missing traces the operator must add on the VNA. |
| `src/support/AntennaFunctions/computePathGains.m` | Loop over `PortMap.paths()`, call `measureAntennaGain` per path, return a per-path gain struct/array keyed by device + path. |
| `src/support/AntennaFunctions/calculateReciprocity.m` | Compute §3.2 magnitude/phase deltas for AUT-internal and cross pairs. |
| `src/support/AntennaFunctions/calculateRadiationEfficiency.m` | Compute §3.3 per AUT device. |
| `src/support/SupportFunctions/readReferenceGainFile.m` | Unified reference-gain reader: existing CSV (boresight `GaindBi` row) **and** the new `.s2p`/Touchstone path (see OPEN DECISION #1 — semantics must be settled first). Returns `freqHz`, `gaindBi`. |
| `src/support/AntennaFunctions/createNPortResultsTable.m` | Long/tidy results table builder (see §5). |
| `src/support/InstrumentControl/tests/sim/test_nport.m` | Sim verification on a simulated 4-port VNA; plus 2-port regression parity test. |

### 4.2 Modified files (Claude can edit — plain `.m`)

| File | Change |
|---|---|
| `AntennaMeasurementConfig.m` | Add `PortMap` property; `fromApp` reads the VNA-tab port table; `applyToApp` writes it back; extend `validateCore_`; include in JSON round-trip. |
| `runAntennaMeasurement.m` | Dispatch: if the map is the legacy 2-port shape, keep the existing branch; otherwise call the n-port path (`measureAllTraces` → `mapVNATraces` → `computePathGains` + `calculateReciprocity` + `calculateRadiationEfficiency` → long results table). Share the angle-sweep / progress-dialog / save-load scaffolding. |
| `createAntennaResultsTable.m` | Keep for legacy; new runs use `createNPortResultsTable.m`. |
| `saveData.m` / `loadData.m` / `processAntennaData.m` | Make long-format aware; add a format-version tag so old files still load (see OPEN DECISION #5). |
| `plotAntenna2DRadiationPattern.m` / `plotAntenna3DRadiationPattern.m` / `createAntenna3DRadiationPattern.m` | Filter by selected AUT device + feed port. |

### 4.3 App Designer edits — **USER MUST DO (binary `.mlapp`, Claude cannot edit)**

`src/ARES.mlapp`, **VNA tab** (existing handles: `VNATab`, `VNAGridLayout`,
`VNADropDown`, `VNAStartFrequency`, `VNAEndFrequency`, `VNASweepPoints`,
`VNAChangeSmoothingPoints`, `VNAStatusLabel`, `ReferenceGainFileField`):

1. Add a **Port Map `uitable`** on `VNAGridLayout` — one row per VNA port, columns
   **Port | Device Name | Role** (Role = dropdown AUT/Reference/Unused). Optionally
   auto-size rows to the connected VNA's port count.
2. Add a **Reference `.s2p` picker** per reference device (or reuse
   `ReferenceGainFileField`) and a **Spacing** field (per-path vs global — OPEN
   DECISION #3).
3. **Plot tab:** add axes for **radiation efficiency vs frequency** and
   **reciprocity Δ vs frequency**, plus an **AUT / feed-port selector** dropdown.
4. Wire each callback to a **one-line call** into a `src/support` function
   (Claude will provide those bodies) so the `.mlapp` holds no real logic.

## 5. Results data model

Move from the fixed 11-column wide table to a **long/tidy** schema that scales to
any N and any device count:

```
Theta_deg | Phi_deg | Frequency_MHz | Device | Role | DrivenPort | ReceivePort
          | Sparam ("S31") | Quantity | Value
```

`Quantity ∈ {Gain_dBi, ReturnLoss_dB, ReturnLoss_deg, Efficiency, ReciprocityDelta_dB, ReciprocityDelta_deg, AbsoluteGain_dBi}`.

This is the largest ripple (touches save/load/process/plot) and is the main cost
of the feature. A format-version tag keeps legacy wide-format files loadable.

## 6. Verification strategy

The canonical repo currently has **no `tests/sim` harness** (SimTransport.m is
present; the scripts are not committed here). First re-establish
`src/support/InstrumentControl/tests/sim/` in this repo, then:

- **Unit tests (pure functions):** `PortMap` validation/enumeration,
  `mapVNATraces` missing-trace detection, `computePathGains`,
  `calculateReciprocity`, `calculateRadiationEfficiency`,
  `readReferenceGainFile`.
- **Regression parity:** legacy 2-port map through the new code path must equal
  current `runAntennaMeasurement` output.
- **Sim end-to-end:** simulated 4-port VNA with a full configured trace set
  (S11 S22 S33 S44 + both-direction cross terms); assert path gains and
  reciprocity deltas.
- All via `SimTransport` (headless), matching the existing OO-refactor test
  approach.

## 7. Sequencing / phase gates

1. **P1 — PortMap + config + validation.** Pure data + tests. No behavior change.
2. **P2 — `mapVNATraces`** over `measureAllTraces`.
3. **P3 — per-path gain + reciprocity + efficiency.** Pure functions; 2-port
   parity gate must pass here.
4. **P4 — long-format results + save/load/process** (+ format version).
5. **P5 — `runAntennaMeasurement` dispatch**, end-to-end on sim.
6. **P6 — (USER, App Designer)** VNA-tab port map + plot selectors + new axes,
   wired to the P1–P5 functions.

Each phase is independently sim-testable; nothing ships until the 2-port parity
gate (P3) is green.

## 8. OPEN DECISIONS — confirm before implementation

1. **`.s2p` reference-gain semantics.** Touchstone `.s2p` stores S-parameters,
   not gain-vs-frequency. Today's reference file is a CSV with a `GaindBi`
   column. If the reference gain is truly a gain curve, a CSV (`freq, dBi`) is
   the natural container; if you genuinely have `.s2p`, we need the rule to turn
   S-params into `Gain_reference(f)` (datasheet gain? gain-transfer standard?).
   **This blocks `readReferenceGainFile.m`.**
2. **Reciprocity reporting.** AUT-internal only, cross-boundary only, or both?
   Any pass/fail threshold on the circulation Δ?
3. **Spacing.** One global spacing, or a distinct distance per (AUT-port,
   Reference-port) path?
4. **Scan type.** Is self-circulation a boresight frequency sweep only, or a full
   angular pattern? (Framework supports both; sets the default.)
5. **Results-schema migration.** OK to switch new runs to long format with a
   version tag + legacy reader, rather than editing old files?
6. **Gain method.** For n-port, is it always comparison-against-reference (drop
   the two-antenna identical-pair `/2` method)?
```
