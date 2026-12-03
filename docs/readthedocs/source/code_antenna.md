# Antenna Functions

---

## appendNPortRows.m
`Path: src\support\AntennaFunctions\appendNPortRows.m`

**Description:**

Flattens the per-position quantities from computeNPortQuantities into the long/tidy results schema (createNPortResultsTable) and appends them to T, one row per (frequency, quantity) at the given (theta, phi).

```{admonition} Input Parameters
:class: tip
- T     - the accumulating long results table.
- theta - turntable angle (deg) for this position.
- phi   - tower angle (deg) for this position.
- q     - struct from computeNPortQuantities.
```

```{admonition} Output Parameters
:class: tip
- T     - the table with this position's rows appended.
```

---

## calculateAbsoluteAntennaGain.m
`Path: src\support\AntennaFunctions\calculateAbsoluteAntennaGain.m`

**Description:**

This function calculates the absolute gain of a test antenna in decibels relative to an isotropic radiator (dBi). The gain is computed based on the input realized gain and the return loss.

```{admonition} Input Parameters
:class: tip
- realizedGain    - A scalar or vector containing the realized antenna gain in dBi for the test antenna.
- sParameter_dB   - A scalar or vector of S22 values (in dB), representing the magnitude of return loss between two antennas.
```

```{admonition} Output Parameters
:class: tip
- absoluteGain    - A vector containing the calculated absolute antenna gain in dBi for the test antenna.
```

---

## calculateRadiationEfficiency.m
`Path: src\support\AntennaFunctions\calculateRadiationEfficiency.m`

**Description:**

Estimates radiation efficiency for each AUT transmitter port from the power that is neither reflected nor coupled into the AUT's OWN other ports (power delivered to a reference antenna is radiated, so it is not subtracted): eta_t(f) = 1 - sum_{j in AUT ports} |S_{j,t}(f)|^2 For a leaky-wave AUT driven at port 1 (through-port 2 also AUT) this is eta = 1 - |S11|^2 - |S21|^2. Efficiency is reported only for transmitter ports whose role is AUT.

```{admonition} Input Parameters
:class: tip
- freqHz  - sweep frequencies (Hz), vector (passed through for context).
- S       - containers.Map "Sij" -> complex vector (measureComplexByName).
- portMap - PortMap; uses AUT ports (role) and transmitter ports.
```

```{admonition} Output Parameters
:class: tip
- results - struct array with fields TxPort, EfficiencyLinear (vector, may be <0 if uncalibrated/noisy) and EfficiencydB = 10*log10(max(eta, eps)).
```

---

## calculateReciprocity.m
`Path: src\support\AntennaFunctions\calculateReciprocity.m`

**Description:**

Computes the forward/reverse asymmetry of every used-port pair, i.e. the departure from reciprocity (S_ij ~= S_ji). For a normal reciprocal network the deltas are ~0; a non-reciprocal ("self-circulating") device shows a consistent one-sided magnitude/phase delta across frequency. Interpretation of the result (whether a given delta indicates circulation, and any threshold) is left to the analyst; this function just produces the raw comparison per pair.

```{admonition} Input Parameters
:class: tip
- freqHz  - sweep frequencies (Hz), vector (passed through for context).
- S       - containers.Map "Sij" -> complex vector (measureComplexByName).
- portMap - PortMap; reciprocityPairs() defines the pairs compared.
```

```{admonition} Output Parameters
:class: tip
- results - struct array, one element per used-port pair, with fields: PortA, PortB, SParamFwd (S_ba), SParamRev (S_ab),
- MagDeltadB     = |S_ba|dB - |S_ab|dB   (vector)
- PhaseDeltadeg  = angle(S_ba) - angle(S_ab), wrapped to +-180.
```

---

## checkReferenceSpacing.m
`Path: src\support\AntennaFunctions\checkReferenceSpacing.m`

**Description:**

Reads the antenna spacing a reference gain file was measured at (the "Antenna Spacing (m)" line of its ARES file header, see buildMeasurementHeader) and tells the user when it differs from the current setup spacing by more than 1 cm. Files saved before the header existed have no spacing, so nothing is shown.

```{admonition} Input Parameters
:class: tip
- app  - ARES application object (uses setupSpacing and UIFigure).
- file - path of the reference gain file.
```

```{admonition} Output Parameters
:class: tip
- spacing_m - spacing recorded in the reference file (m), or NaN if none.
```

---

## computeNPortQuantities.m
`Path: src\support\AntennaFunctions\computeNPortQuantities.m`

**Description:**

Per-position core of the n-port antenna measurement: given one sweep of complex S-parameters, compute every derived quantity for the configured PortMap. This is deliberately separated from the app/orchestration so it can be verified headlessly.

```{admonition} Input Parameters
:class: tip
- freqHz   - sweep frequencies (Hz), vector.
- S        - containers.Map "Sij" -> complex vector (measureComplexByName).
- portMap  - PortMap.
- spacing  - antenna separation (m), scalar.
- refGains - containers.Map Reference-device-name -> struct(freqHz,gaindBi).
```

```{admonition} Output Parameters
:class: tip
- q - struct with fields:
- freqHz        - the frequency vector (column)
- pathGains     - computePathGains result (AUT<->Reference paths)
- insertionLoss - struct array per Tx->Rx path: TxPort, RxPort, SParam, InsertionLossdB, InsertionLossdeg
- reciprocity   - calculateReciprocity result
- efficiency    - calculateRadiationEfficiency result
- returnLoss    - struct array per used port: Port, Direction, ReturnLossdB, ReturnLossdeg
```

---

## computePathGains.m
`Path: src\support\AntennaFunctions\computePathGains.m`

**Description:**

Computes antenna gain for every GAIN path declared by a PortMap: a Transmitter -> Receiver path whose two ends cross the AUT <-> Reference boundary. Gain is computed for the AUT end from the transmission S_{Rx,Tx} using the reference end's known gain (comparison method, reusing measureAntennaGain: Gain = |S| - FSPL - Gain_ref). Transmit->receive paths that do NOT cross AUT<->Reference (AUT->AUT through paths, Reference->Reference) are not gain measurements and are skipped here; their raw transmission is still recorded as insertion loss by computeNPortQuantities.

```{admonition} Input Parameters
:class: tip
- freqHz   - sweep frequencies (Hz), vector.
- S        - containers.Map "Sij" -> complex vector (measureComplexByName).
- portMap  - PortMap describing Transmitter/Receiver + AUT/Reference.
- spacing  - antenna separation (m), scalar.
- refGains - containers.Map (double key = PORT) -> struct(freqHz,gaindBi), one entry per reference port (from readReferenceGainFile).
```

```{admonition} Output Parameters
:class: tip
- results - struct array, one per gain path, with fields: TxPort, RxPort, RefPort, AUTPort, SParam (forward label) and GaindBi.
```

---

## confirmRunWithoutGain.m
`Path: src\support\AntennaFunctions\confirmRunWithoutGain.m`

**Description:**

Asks the user to confirm an antenna run that has no reference gain data, before anything moves. Such a run still saves the S-parameters and insertion loss (plotted as a relative pattern), but no gain, which is easy to miss until a long sweep has finished. Cancel is the default answer.

```{admonition} Input Parameters
:class: tip
- app     - ARES application object (uses UIFigure).
```

```{admonition} Output Parameters
:class: tip
- proceed - true if the user chose Continue.
```

---

## createAntenna3DRadiationPattern.m
`Path: src\support\AntennaFunctions\createAntenna3DRadiationPattern.m`

**Description:**

This function generates a 3D radiation pattern plot for antennas in App Designer environments. It creates a visually informative 3D representation of radiation patterns without dependencies on internal MATLAB functions. The function:

- Renders a 3D surface representation of radiation pattern data.
- Draws reference coordinate system with x, y, z axes and plane indicators.
- Provides visual indicators for azimuth and elevation angles.
- Supports proper scaling and normalization of magnitude data.

```{admonition} Input Parameters
:class: tip
- axes      - Target UIAxes object where the pattern will be rendered.
- Magnitude - Matrix of magnitude values (dBi) corresponding to the pattern.
- Theta     - Vector of $\theta$ angles in degrees (elevation angle).
- Phi       - Vector of $\phi$ angles in degrees (azimuth angle).
```

```{admonition} Output Parameters
:class: tip
- None. The function modifies the provided axes object directly.
```

---

## createAntennaParametersTable.m
`Path: src\support\AntennaFunctions\createAntennaParametersTable.m`

**Description:**

This function generates a table of all possible combinations of $\theta$ and $\phi$ angles for antenna testing. The function ensures that the input angles are properly processed and sorted for efficient use in antenna measurements: one $\phi$ cut at a time, $\theta$ ascending in the turntable's own angle range within each cut.

```{admonition} Input Parameters
:class: tip
- Theta      - A vector of theta angles (in degrees). The angles can range from -180 to 180.
- Phi        - A vector of phi angles (in degrees). The angles can range from -180 to 180.
- ThetaRange - (Optional) The turntable's angle range, "-180to180" (default) or "0to360". Positions are sorted by the angle actually sent to the turntable so it sweeps in one direction.
```

```{admonition} Output Parameters
:class: tip
- ParametersTable - A table containing all combinations of Theta in (degrees) and Phi in (degrees).
```

---

## createAntennaResultsTable.m
`Path: src\support\AntennaFunctions\createAntennaResultsTable.m`

**Description:**

This function initializes and preallocates a results table for storing antenna test measurements. The results table is designed to hold various antenna parameters for a given number of measurements. It contains the following columns:

- Theta (deg)
- Phi (deg)
- Frequency (MHz)
- Gain (dBi)
- Return Loss (dB)
- Return Loss (deg)
- Return Loss Reference (dB)
- Return Loss Reference (deg)
- Insertion Loss (dB)
- Insertion Loss (deg)
- Absolute Gain (dBi)

```{admonition} Input Parameters
:class: tip
- totalMeasurements - The total number of measurements (rows) to allocate in the results table.
```

```{admonition} Output Parameters
:class: tip
- ResultsTable      - The preallocated table.
```

---

## createNPortResultsTable.m
`Path: src\support\AntennaFunctions\createNPortResultsTable.m`

**Description:**

Creates the long/tidy results table used by n-port antenna measurements. Unlike the fixed-column 2-port table (createAntennaResultsTable), this schema scales to any number of devices, ports and derived quantities: every value is one row tagged by position, frequency, the device/port it belongs to, the S-parameter it came from, and which quantity it is.

**Columns**

- Theta (deg), Phi (deg), Frequency (MHz), Driven Port, Receive Port, S-Parameter, Quantity, Value (Driven Port = transmitter, Receive Port = receiver for a path; both equal the port for a return-loss row; Receive Port is NaN for a per-transmitter efficiency row.) QUANTITY is one of: 'Gain (dBi)', 'Return Loss (dB)', 'Return Loss (deg)', 'Reciprocity Mag Delta (dB)', 'Reciprocity Phase Delta (deg)', 'Radiation Efficiency'. The presence of the Quantity/Value columns is how loadData/processAntennaData recognises the n-port format.

```{admonition} Input Parameters
:class: tip
- numRows - rows to preallocate (default 0 for an empty template).
```

```{admonition} Output Parameters
:class: tip
- ResultsTable - the typed (possibly empty) table.
```

---

## homeLinearSlider.m
`Path: src\support\AntennaFunctions\homeLinearSlider.m`

**Description:**

Homes the EMCenter linear slider. Bench/operator convenience wrapper: opens its own connection, homes, and closes. This is now a thin wrapper over the EmCenterSlider driver. The pre-home fault check, the AXIS1:*OPC?-only wait loop, the timeout, the post-home fault check and the socket cleanup all live in EmCenterSlider.home(). Notably the driver preserves the fix this script originally introduced: the wait loop polls *OPC? and NOTHING else, because sending AXIS:ZERO mid-move (as the pre-2026 script did) corrupts the controller's position reference and makes HOME fail or hang.

```{admonition} Input Parameters
:class: tip
- None
```

```{admonition} Output Parameters
:class: tip
- None
```

**Errors**

- Throws an error (does NOT silently ignore) if:
- The device reports a fault code before homing  (EmCenterSlider:PreHomeFault)
- Homing does not complete within the timeout    (EmCenterSlider:HomeTimeout)
- The device reports a fault code after homing   (EmCenterSlider:PostHomeFault)

**Recovery (slider stuck at a hardware limit)**

- If the slider has tripped a hardware limit and HOME fails, run the following sequence manually before calling this function again: s = EmCenterSlider();            % 192.168.0.100:1206, axis 1 s.writeline('AXIS1:CR');         % disable soft limits s.writeline('AXIS1:CC');         % jog backwards (away from limit) s.writeline('AXIS1:ST');         % stop when clear of limit s.writeline('AXIS1:NCR');        % re-enable soft limits delete(s); Then call homeLinearSlider() normally.

---

## measureAntennaGain.m
`Path: src\support\AntennaFunctions\measureAntennaGain.m`

**Description:**

This function calculates the gain of a test antenna in decibels relative to an isotropic radiator (dBi). The gain is computed based on the input test frequency, S-parameters, and the spacing between the antennas. The function calculates the antenna gain using one of two methods:

- **Comparison Antenna Method**: If reference gain and frequency values are provided, the antenna gain is calculated by interpolating the reference gain at the test frequencies.
- **Two Antenna Method**: If no reference data is provided, the function assumes the test antennas are identical.

```{admonition} Input Parameters
:class: tip
- TestFrequency   - A scalar or vector of frequency values in Hz at which the antenna gain is measured.
- sParameter_dB   - A scalar or vector of S21 values (in dB), representing the magnitude of power transfer between two antennas.
- Spacing         - A scalar value representing the distance in meters between the two antennas being tested.
- ReferenceGain   - (Optional) A vector of reference antenna gain values (in dBi). Used for the Comparison Antenna Method.
- ReferenceFrequency - (Optional) A vector of frequencies (in Hz) corresponding to the reference antenna gain values.
```

```{admonition} Output Parameters
:class: tip
- antennaGain     - A vector containing the calculated antenna gain in dBi for the test antenna, at the specified test frequencies.
```

---

## measureSParameters.m
`Path: src\support\AntennaFunctions\measureSParameters.m`

**Description:**

This function measures 2-port S-parameters (S11, S21, S22) with magnitude in dB and phase in degrees using a Vector Network Analyzer (VNA). Depending on the `smoothingPoints` input, the function reads either smoothed or raw measurement data.

- **Smoothed Data**: If smoothing is enabled (smoothingPoints > 1), the function retrieves the smoothed magnitude data and the phase data. ARES applies smoothing on the VNA to the magnitude traces only; phase traces are left unsmoothed because averaging across the ±180° wrap gives false values.
- **Raw Data**: If smoothing is disabled (smoothingPoints = 1), the function retrieves raw data in the form of complex S Parameters and calculates the magnitude and phase from the complex data.

```{admonition} Input Parameters
:class: tip
- VNA                 - The instrument object for the VNA, used for communication and measurement control.
- smoothingPoints     - The number of smoothing applied to the S-parameters data.  Has to be less than 25% the number of sweep points
```

```{admonition} Output Parameters
:class: tip
- sParamdB            - A cell array containing the magnitude data (in dB) for each S-parameter.
- sParamPhase         - A cell array containing the phase data (in degrees) for each S-parameter.
- freqValues          - A vector containing the frequency sweep values (in Hz) corresponding to the S-parameters.
```

---

## plotAntenna2DRadiationPattern.m
`Path: src\support\AntennaFunctions\plotAntenna2DRadiationPattern.m`

**Description:**

This function generates and displays several 2D plots related to antenna measurements. It extracts the relevant antenna data based on user-selected $\theta$, $\phi$, gain, and frequency values. It updates four axes in the application UI to display the following plots: The Gain dropdown picks which pattern to show (see antennaPlotSeries): a gain column of a 2-port file, the gain of one AUT <-> reference path of an n-port file, or "All (overlay)" to draw every one together.

- Gain vs. Frequency at a fixed $\theta$/$\phi$ angle.
- Gain vs. Angle ($\theta$ and $\phi$ cuts) at a fixed frequency.
- Return Loss vs. Frequency at a fixed $\theta$/$\phi$ angle.
- Polar Radiation Pattern ($\theta$ and $\phi$ cuts).

```{admonition} Input Parameters
:class: tip
- app  - Application object containing the antenna measurement data and plot handles.
```

```{admonition} Output Parameters
:class: tip
- None
```

---

## plotAntenna3DRadiationPattern.m
`Path: src\support\AntennaFunctions\plotAntenna3DRadiationPattern.m`

**Description:**

This function generates a 3D radiation pattern plot for the antenna based on the specified frequency and gain type. It creates a 3D visualization of the antenna's radiation characteristics using theta, phi, and gain values from the application data. The function:

- Extracts the antenna gain data for the selected frequency
- Processes angle data for consistent representation
- Creates a properly formatted gain matrix
- Renders the 3D radiation pattern with appropriate visual elements
- Displays appropriate error or warning messages if data is inconsistent or invalid.

```{admonition} Input Parameters
:class: tip
- app  - Application object containing the antenna measurement data and UI components.
```

```{admonition} Output Parameters
:class: tip
- None - The function updates the application's UI components directly.
```

---

## plotNPortAntenna.m
`Path: src\support\AntennaFunctions\plotNPortAntenna.m`

**Description:**

Plots the currently selected n-port quantity from app.Antenna_Data (the long/tidy results table) onto the app's n-port axes, one line per (device, port/path) series versus frequency at boresight. Reads these app components (all optional — the function no-ops on any that are missing, so it is safe to add before the App Designer UI exists): app.NPortPlot             - uiaxes to draw on (REQUIRED to draw) app.NPortQuantityDropDown - which Quantity to show (default Gain (dBi))

```{admonition} Input Parameters
:class: tip
- app - ARES application object.
```

---

## plotReferenceAntenna.m
`Path: src\support\AntennaFunctions\plotReferenceAntenna.m`

**Description:**

Plots the reference antennas' gain and return loss versus frequency, serving as a baseline for comparison with DUT (Device Under Test) measurements. The references are the Browse Reference file and every reference port's own gain file from the VNA tab's port map (see referenceAntennaCurves). The ReferenceViewDropDown picks one of them or "All (overlay)". The function:

- Clears existing plots for gain and return loss.
- Refreshes the dropdown with the references currently loaded.
- Plots gain (dBi) and return loss (dB) vs frequency (MHz) for the selected reference(s).
- Enhances visual appearance of plots using standardized formatting.

```{admonition} Input Parameters
:class: tip
- app - Application object containing the reference antenna measurement data and associated plot handles.
```

```{admonition} Output Parameters
:class: tip
- None
```

---

## referenceAntennaCurves.m
`Path: src\support\AntennaFunctions\referenceAntennaCurves.m`

**Description:**

Collects every reference antenna loaded in the app, for the Reference Antenna tab: Port-map files are re-read only when they change on disk (cached by path, column and modified time). A file that cannot be read is skipped.

- the file loaded with Browse Reference (app.ReferenceGainFile), and
- each reference port's own gain file picked in the VNA tab's port map (PortMapTable.UserData).

```{admonition} Input Parameters
:class: tip
- app  - ARES application object.
```

```{admonition} Output Parameters
:class: tip
- refs - struct array with fields Label, FrequencyMHz, GaindBi, ReturnLossdB (column vectors).
```

---

## resetLinearSlider.m
`Path: src\support\AntennaFunctions\resetLinearSlider.m`

**Description:**

TODO: Convert script into function and call from the app to reset the slider. Use the InstrumentFactory.

---

## runAntennaMeasurement.m
`Path: src\support\AntennaFunctions\runAntennaMeasurement.m`

**Description:**

This function executes a 2D antenna gain measurement sweep using a dual-axis positioner (Theta and Phi) and a VNA. The function automates rotation, measurement, data logging, and visualization of antenna radiation patterns. The sweep is performed across a user-defined frequency range and angular grid, capturing S-parameters and calculating gain, return loss, and path loss. Data is saved to the disk and loaded into the app for plotting. Additionally the user is able to manually stop the test run from within the application. If an error occurs:

- The errors are caught, reported via the app interface, and saved to the error log.
- Positioners are safely stopped in case of interruption or failure.

```{admonition} Input Parameters
:class: tip
- app - Application object that holds hardware interfaces, user settings, UI elements, and measurement parameters.
```

```{admonition} Output Parameters
:class: tip
- None  (Results are saved to the user's machine and updated in the application UI).
```

---

## runNPortAntennaMeasurement.m
`Path: src\support\AntennaFunctions\runNPortAntennaMeasurement.m`

**Description:**

General n-port (e.g. 4-port) antenna measurement sweep. Dispatched from runAntennaMeasurement whenever the configured PortMap is not the legacy 2-port shape. For each angular position it reads the complex S-parameters the PortMap needs, computes per-path gain, non-reciprocity and radiation efficiency, and accumulates them into the long/tidy results table (createNPortResultsTable). Data is saved and reloaded into the app. The per-position measurement + math lives in tested, hardware-free helpers (measureComplexByName, computeNPortQuantities, appendNPortRows); this function is the app-coupled orchestration (positioner, progress dialog, save/load) around them.

```{admonition} Input Parameters
:class: tip
- app - ARES application object (hardware handles, UI, settings).
- cfg - AntennaMeasurementConfig snapshot whose PortMapping describes the AUT / Reference port assignment.
```

```{admonition} Output Parameters
:class: tip
- None (results saved to disk and loaded into the app).
```

---

## selectedPlotSeries.m
`Path: src\support\AntennaFunctions\selectedPlotSeries.m`

**Description:**

The gain pattern(s) picked in the Plot tab's Gain dropdown: one series, or all of them for "All (overlay)". Falls back to the first available series if the dropdown's choice is not in the data (e.g. right after loading a different file).

```{admonition} Input Parameters
:class: tip
- app    - ARES application object.
```

```{admonition} Output Parameters
:class: tip
- series - struct array from antennaPlotSeries (empty if the data has nothing to plot).
```

---

## setLinearSlider.m
`Path: src\support\AntennaFunctions\setLinearSlider.m`

**Description:**

Moves the EMCenter linear slider to a target position at the requested speed preset. Bench/operator convenience wrapper: opens its own connection, moves, and closes. This is now a thin wrapper over the EmCenterSlider driver. The bounds checking, already-at-target tolerance, DIR? poll loop, timeout-then-STOP behaviour and socket cleanup that used to be written out here all live in EmCenterSlider.moveTo(), so the bench script and the app's antenna measurements drive the hardware through exactly one implementation instead of two copies that can drift.

```{admonition} Input Parameters
:class: tip
- speedPreset    - Integer between 1 (slowest) and 8 (fastest).
- targetPosition - Target position in cm. Must be within the device's mechanical limits.
```

```{admonition} Output Parameters
:class: tip
- None
```

**Errors**

- Throws an error (does NOT silently ignore) if:
- speedPreset is outside [1, 8]
- targetPosition is outside the mechanical limits  (EmCenterSlider:TargetOutOfRange)
- Motion does not complete within the timeout      (EmCenterSlider:MoveTimeout)

---

## updateGainTypeDropDown.m
`Path: src\support\AntennaFunctions\updateGainTypeDropDown.m`

**Description:**

Fills the Plot tab's Gain dropdown with the gain patterns the loaded data actually has (see antennaPlotSeries), plus "All (overlay)" when there is more than one. Keeps the current choice when it is still available.

```{admonition} Input Parameters
:class: tip
- app - ARES application object.
```

```{admonition} Output Parameters
:class: tip
- None.
```

---

## updateNPortPlotDropdowns.m
`Path: src\support\AntennaFunctions\updateNPortPlotDropdowns.m`

**Description:**

Populates the n-port plot quantity dropdown from the loaded n-port results in app.Antenna_Data (the quantities actually present). Safe to call for legacy (2-port) data or before the UI exists: it no-ops unless the data is in the n-port long format and the dropdown is present.

```{admonition} Input Parameters
:class: tip
- app - ARES application object.
```

---

## validateAntennaMeasurement.m
`Path: src\support\AntennaFunctions\validateAntennaMeasurement.m`

**Description:**

This function performs the following validation checks on the antenna test setup. If any condition is not met, the function displays an appropriate message and prompts the user to correct the configuration.

- Whether the VNA, EMCenter, and EMSlider are connected.
- Whether the start and end frequencies are specified (end >= start; equal means a single frequency).
- Whether the number of sweep points and smoothing points are valid.
- Whether the antenna's physical size is specified.
- Whether the turntable scan settings (mode, start angle, step angle, end angle) are configured.
- Whether the tower scan settings (mode, start angle, step angle, end angle) are configured.

```{admonition} Input Parameters
:class: tip
- app     - Application object containing the antenna setup configuration.
```

```{admonition} Output Parameters
:class: tip
- isValid - Logical value. `true` if the configuration is valid; otherwise, `false`.
```

