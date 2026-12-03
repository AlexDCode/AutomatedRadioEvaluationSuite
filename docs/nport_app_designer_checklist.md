# N-Port VNA — App Designer Integration Checklist

Track A (all backend logic) is implemented in `src/support/` and verified
headlessly (`src/support/InstrumentControl/tests/sim/test_nport.m`,
`test_PortMap.m` — both green, checkcode clean). The **only** remaining work is
UI wiring inside `src/ARES.mlapp`, which must be done in **MATLAB App Designer**
(the `.mlapp` is binary and cannot be edited outside it).

Everything below is designed so the `.mlapp` holds **no logic** — each callback
is a one-line call into a verified `src/support` function. Component **names
must match exactly** (the backend looks them up by name; wrong name = silently
ignored, not an error).

The feature degrades safely: until these components exist (or while the "More"
panel is collapsed), `fromApp` falls back to the legacy 2-port map and ARES
behaves exactly as it does today.

---

## 0. The "More / Advanced" panel (defaults to today's 2-port measurement)

Put everything in sections 1–3 inside a **collapsible panel** on the VNA tab that
is **hidden by default**, revealed by a "More" (or "Advanced setup") button:

- Add a `Button`/`StateButton` labelled "More"; its callback toggles the panel's
  `Visible`.
- Keep the panel **hidden on startup**. While hidden, leave `PortMapTable.Data`
  empty (or don't populate it) — `fromApp` then returns the legacy 2-port map and
  the measurement runs exactly as it does today. **No other default needed.**
- The moment the user opens the panel and configures ports, the dispatch picks
  up the n-port path automatically.

So a casual user never sees any of this; a power user clicks "More."

---

## 1. VNA tab — port table (inside the panel, REQUIRED for n-port)

**Add a `uitable`** on the advanced panel (just drop it in; do NOT set
ColumnName/ColumnFormat in the Inspector). Name the handle **`PortMapTable`**.

Do the setup **in code** (a `startupFcn`, or a "Detect Ports" button callback) —
App Designer's auto-generated component code is greyed/locked, so setup lines go
in an editable callback:

```matlab
app.PortMapTable.Data = PortMap(N).toPortRows();   % N = 2 or 4; Port|Direction|Role
app.PortMapTable.ColumnEditable = [false true true];
```

- `toPortRows` returns **categorical** Direction and Role columns, so App
  Designer renders those editable cells as **in-cell dropdowns automatically** —
  there is **no ColumnFormat to set** (the Inspector doesn't expose it, and it is
  ignored whenever a uitable's `Data` is a table). `Port` stays read-only.
- The **gain file is NOT a column here** — it lives in the PortMap in the
  backend but is uploaded separately (section 2), keeping this table simple.

To add a startupFcn: Code View → Code Browser → **Callbacks** tab → **+** →
**StartupFcn** (or right-click the `UIFigure` → Callbacks → Add StartupFcn).

For the leaky-wave example the user sets: port 1 → `Transmitter`, `AUT`;
port 2 → `Receiver`, `AUT`; port 3 → `Receiver`, `Reference`.

**No change needed to the Start/measure button.** It already calls
`runAntennaMeasurement(app)`, which auto-dispatches: a configured map routes to
`runNPortAntennaMeasurement`; the collapsed/default map keeps the original path.

**Validation (optional but recommended).** Before launching, you can surface map
errors in a dialog:

```matlab
cfg = AntennaMeasurementConfig.fromApp(app);
if ~cfg.validate(app.UIFigure), return; end     % shows a uialert on bad maps
```

---

## 2. VNA tab — reference gain upload (inside the panel, separate from the table)

The reference antenna's gain is uploaded **separately**, not typed into the
table. Add two components (they can be small/read-only labels the button fills):

| Component | Handle | Holds |
|---|---|---|
| `EditField` / `Label` | `NPortReferenceGainFile` | the chosen `.csv` path (its `.Value`) |
| `DropDown` / `Label` | `NPortReferenceGainColumn` | the chosen gain column (its `.Value`) |

Add an **"Upload Reference Gain…"** button whose callback picks the file and
column:

```matlab
[fn, pth] = uigetfile({'*.csv','ARES data'});
if isequal(fn,0), return; end
file = fullfile(pth, fn);
[~, ~, cols] = readReferenceGainFile(file);          % list the gain columns
col = cols(1);
if numel(cols) > 1
    idx = listdlg('ListString', cellstr(cols), 'SelectionMode','single', ...
                  'PromptString','Reference gain column:');
    if isempty(idx), return; end
    col = cols(idx);
end
app.NPortReferenceGainFile.Value   = char(file);
app.NPortReferenceGainColumn.Value = char(col);
```

That's all — `AntennaMeasurementConfig.fromApp` automatically attaches this
file/column to whichever port(s) you marked `Reference` in the table. (This is
the **single-reference** design: one uploaded file applies to every reference
port. For distinct files per reference port, tell me and I'll extend it.)

---

## 3. VNA traces — nothing to add

ARES now **creates the traces the port map needs automatically** at the start of
every n-port run (`VNAInstCtrl.ensureTraces`), so there is no toggle to add.
Existing traces are reused, missing ones are added: Keysight PNA gets named
`ARES_Sij` measurements in display window 3; Copper Mountain grows the channel's
trace count (rebuilt with only the needed traces if it would pass 16). The
operator still has to **calibrate** the channel (full n-port cal covering every
used port) before the run. Not yet verified on hardware.

---

## 4. Plot tab — n-port views (REQUIRED to view n-port results)

n-port results are stored long/tidy in `app.Antenna_Data`; the legacy 2-port
plot can't render them. Add:

| Component | Handle | Notes |
|---|---|---|
| `UIAxes` | `NPortPlot` | where series are drawn |
| `DropDown` | `NPortQuantityDropDown` | which quantity to plot |

Wire callbacks (both dropdowns' `ValueChangedFcn`):

```matlab
plotNPortAntenna(app);
```

You do **not** populate the dropdown `Items` by hand — after a measurement the
orchestrator already calls `updateNPortPlotDropdowns(app)` then
`plotNPortAntenna(app)`. When the user **loads** a saved n-port file, call the
same two lines at the end of that load callback:

```matlab
updateNPortPlotDropdowns(app);
plotNPortAntenna(app);
```

Quantities that will appear: `Gain (dBi)`, `Insertion Loss (dB)`,
`Insertion Loss (deg)`, `Return Loss (dB)`, `Return Loss (deg)`,
`Reciprocity Mag Delta (dB)`, `Reciprocity Phase Delta (deg)`,
`Radiation Efficiency`. Each is drawn as one line per port/path (labelled by
S-parameter) versus frequency at boresight. (The existing `EfficiencyPlot` axis /
`PlotTypeDropDown` can be repurposed instead of new components if you prefer —
just keep the handle names above, or tell me the names you use and I'll retarget
the two functions.)

---

## 5. What NOT to touch

- **Start/measure button** — no change (dispatch is internal to
  `runAntennaMeasurement`).
- **`setupSpacing`** — already used; nothing new.
- **Legacy antenna plots / dropdowns** — untouched; the legacy path is
  bit-identical.

---

## 6. Smoke test after wiring (in the app)

1. Open the "More" panel; click Detect Ports → table shows N rows.
2. Set each port's Direction (Transmitter/Receiver) and Role (AUT/Reference);
   click "Upload Reference Gain…" and pick the `.csv` + column.
3. Calibrate the VNA channel (ARES creates the needed traces itself).
4. Run a short single-position sweep.
5. Confirm a file is saved, `NPortQuantityDropDown` fills, and `NPortPlot` draws.
6. Switch the quantity dropdown to `Reciprocity Mag Delta (dB)` and to
   `Radiation Efficiency` and confirm the plot updates.
7. Collapse the "More" panel and run again → confirms it falls back to the
   normal 2-port measurement.

If anything doesn't line up, tell me the exact handle names you used and I'll
adjust `plotNPortAntenna` / `updateNPortPlotDropdowns` / `fromApp` to match.
