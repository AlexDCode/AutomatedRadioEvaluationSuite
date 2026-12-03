# Supporting Functions

---

## A2dB.m
`Path: src\support\SupportFunctions\A2dB.m`

**Description:**

The function A2dB converts magnitudes (voltage or current) to dB.

```{admonition} Input Parameters
:class: tip
- A    - Magnitude (voltage or current) in linear scale
```

```{admonition} Output Parameters
:class: tip
- AdB  - Magnitude in decibels (dB)
```

---

## P2dB.m
`Path: src\support\SupportFunctions\P2dB.m`

**Description:**

The function P2dB converts magnitudes (power) to dB.

```{admonition} Input Parameters
:class: tip
- P    - Magnitude (power) in linear scale
```

```{admonition} Output Parameters
:class: tip
- PdB  - Magnitude in decibels (dB)
```

---

## addLineAndLegendContextMenu.m
`Path: src\support\SupportFunctions\addLineAndLegendContextMenu.m`

**Description:**

This function adds a right-click (context) menu to one or more line objects **and their corresponding legend entries** in a MATLAB figure. The context menu provides interactive options to quickly manipulate the line or legend item.

- Menu Items:
- "Hide"   : Sets the line's 'Visible' property to 'off'.
- "Show"   : Sets the line's 'Visible' property to 'on'.
- "Delete" : Deletes the line object from the figure.
- Context menu is automatically attached to both the line object and the corresponding legend entry (if present).

```{admonition} Input Parameters
:class: tip
- hLine   - Handle to a line object or an array of line objects to which the context menu should be added.
- hLegend - Handle to a legend object. If not provided or empty, the current legend is used.
```

```{admonition} Output Parameters
:class: tip
- None
```

**Notes**

- Supports multiple line handles and automatically links each line to its corresponding legend item.
- Uses `EntryContainer.Children` to access legend items (MATLAB R2017b+ syntax).
- Throws an error if a valid line handle is not provided.
- Finds the parent figure of each line to attach the context menu.

---

## addLineContextMenu.m
`Path: src\support\SupportFunctions\addLineContextMenu.m`

**Description:**

This function adds a right-click (context) menu to one or more line objects in a MATLAB figure. The context menu provides quick interactive options to manipulate the line's visibility or delete it directly from the plot.

- Menu Items:
- "Hide"   : Sets the line's 'Visible' property to 'off'.
- "Show"   : Sets the line's 'Visible' property to 'on'.
- "Delete" : Deletes the line object from the figure.

```{admonition} Input Parameters
:class: tip
- hLine - Handle to a line object or an array of line objects to which the context menu should be added.
```

```{admonition} Output Parameters
:class: tip
- None
```

**Notes**

- Throws an error if no valid line handle is provided.
- Automatically finds the parent figure of each line to attach the context menu.
- Supports multiple line handles at once.

---

## antennaPlotData.m
`Path: src\support\SupportFunctions\antennaPlotData.m`

**Description:**

Returns antenna measurement data in the legacy WIDE shape used by the 2D/3D radiation-pattern plots. If app.Antenna_Data is the n-port long/tidy format, it is pivoted (nportToWideAntenna) for the selected gain-path S-parameter; legacy wide data is returned unchanged. This lets the existing radiation plots work for both data formats. The gain path is taken from app.NPortSParameterDropDown if that component exists; otherwise the first gain path in the data is used.

```{admonition} Input Parameters
:class: tip
- app - ARES application object.
```

```{admonition} Output Parameters
:class: tip
- d - a wide-format antenna table.
```

---

## antennaPlotSeries.m
`Path: src\support\SupportFunctions\antennaPlotSeries.m`

**Description:**

Lists every gain pattern in loaded antenna results that the 2D/3D radiation plots can show, so the user picks one (or overlays them) from the Plot tab's Gain dropdown: "Absolute Gain (dBi)". "S32 Gain (dBi)" when two reference horns were used. With no gain data at all (no reference gain file), the insertion loss is offered instead as a RELATIVE pattern (its label says so), since its shape is still the antenna's pattern.

- Legacy 2port (wide) files: each column with "gain" in its name that holds data, e.g. "Gain (dBi)" and
- nport (long) files: the gain of each AUT <> reference path, e.g. "S31 Gain (dBi)" and

```{admonition} Input Parameters
:class: tip
- data   - app.Antenna_Data (legacy wide table or n-port long table).
```

```{admonition} Output Parameters
:class: tip
- series - struct array, one per pattern, with fields:
- Label    - dropdown / legend text
- YLabel   - axis label (unit included)
- Relative - true when it is insertion loss rather than gain
- Data     - table with Thetadeg, Phideg, FrequencyMHz, Value, ReturnLossdB
```

---

## buildMeasurementHeader.m
`Path: src\support\SupportFunctions\buildMeasurementHeader.m`

**Description:**

Builds the metadata block written at the top of an antenna results file (see saveData). It records the setup the data was measured with, so a file explains itself: ARES Measurement File Measurement,Antenna Saved,2026-11-02 14:05:33 Antenna Spacing (m),1.231 Antenna Offset (m),0.8062 ... PORT MAP Port,Direction,Role,Gain File,Gain Column 1,Transmitter,AUT,, 2,Receiver,Reference,C:\cal\horn.csv,Gain (dBi) saveData then writes a line "DATA" and the measurement table. readMeasurementHeader reads it back. Any setting the app does not have is left blank, so this never stops a save.

```{admonition} Input Parameters
:class: tip
- app     - ARES application object.
- portMap - PortMap used for the measurement (PortMap.legacyTwoPort() for the legacy 2-port run).
```

```{admonition} Output Parameters
:class: tip
- header  - cell array, one row per line (rows may have different widths).
```

---

## captureAppScreenshots.m
`Path: src\support\SupportFunctions\captureAppScreenshots.m`

**Description:**

Opens the ARES app, walks every UI tab in turn, and writes a PNG of each one so the interface images in the documentation can be refreshed without taking screenshots by hand. Intended to support the ReadTheDocs workflow alongside extractDocs. Example usage: Each capture is the whole app window, because exportapp works on figures and not on individual panels. Tabs that live inside the PA or Antenna pages therefore appear alongside whatever panel is next to them.

- captureAppScreenshots()
- captureAppScreenshots('./docs/readthedocs/source/assets/auto', 'Size', [1600 1000])

**Requirements**

- Needs an interactive desktop session. exportapp captures a rendered on-screen window, so this will not work under a headless session and is deliberately kept out of the default build tasks. Needs R2020b or newer. Tabs that are missing from the running app are skipped with a warning rather than failing the whole run, so this keeps working when the UI gains or loses a tab.

```{admonition} Input Parameters
:class: tip
- outDir    - (Optional) Folder to write the PNGs into. Defaults to a staging folder under the docs assets so that curated screenshots are never overwritten without review.
- Size      - (Optional) [width height] in pixels for the app window, pinned before capture so images stay consistent between runs. Defaults to [1280 800].
- SettleSec - (Optional) Seconds to wait after selecting a tab before capturing. Defaults to 0.75.
```

```{admonition} Output Parameters
:class: tip
- None   (PNG files are written to outDir).
```

---

## dB2A.m
`Path: src\support\SupportFunctions\dB2A.m`

**Description:**

The function dB2A converts dB to magnitudes (voltage or current)

```{admonition} Input Parameters
:class: tip
- dB    - A scalar of vector of magnitudes in dB
```

```{admonition} Output Parameters
:class: tip
- dBA   - A scalar or vector of magnitudes (voltage or current) in linear scale
```

---

## dB2P.m
`Path: src\support\SupportFunctions\dB2P.m`

**Description:**

The function dB2P converts dB to magnitudes (power)

```{admonition} Input Parameters
:class: tip
- dB  - A scalar of vector of magnitudes in dB
```

```{admonition} Output Parameters
:class: tip
- P   - A scalar or vector of magnitudes (power) in linear scale
```

---

## dBm2W.m
`Path: src\support\SupportFunctions\dBm2W.m`

**Description:**

The function dBm2mag converts dBm to Watts (W).

```{admonition} Input Parameters
:class: tip
- PdBm - Power in (dBm)
```

```{admonition} Output Parameters
:class: tip
- P    -   Power in (W)
```

---

## detectPAMeasurementType.m
`Path: src\support\SupportFunctions\detectPAMeasurementType.m`

**Description:**

Detects the type of Power Amplifier (PA) measurement based on the presence of specific variable names in a dataset. The function checks for Continuous Wave (CW) or Modulated measurement indicators and returns the corresponding measurement mode. If no matching variables are found, the mode is classified as "Unknown". Example usage:

- mode = detectPAMeasurementType(app.PA_DataTable.Properties.VariableNames);

```{admonition} Input Parameters
:class: tip
- varNames - Cell array of variable names to analyze.
```

```{admonition} Output Parameters
:class: tip
- mode - String indicating the detected measurement type:
- "CW"        - Continuous Wave measurement
- "Modulated" - Modulated signal measurement
- "Unknown"   - No matching pattern detected
```

---

## enableLegendToggle.m
`Path: src\support\SupportFunctions\enableLegendToggle.m`

**Description:**

This function enables interactive toggling of plot visibility through the figure legend. When enabled, clicking on any legend entry will hide or show the corresponding plot object (line, patch, or other graphics). This feature improves the user experience by allowing selective visualization of traces without removing them from the plot. The function sets the `ItemHitFcn` callback for the legend to toggle the `Visible` property of the plot object.

```{admonition} Input Parameters
:class: tip
- lgd  - Legend handle created for the target plot. Must be a valid legend object returned by the `legend()` function.
```

```{admonition} Output Parameters
:class: tip
- None
```

**Usage**

```matlab
figure;
plot(x, y1, 'LineWidth', 2); hold on;
plot(x, y2, 'LineWidth', 2);
lgd = legend('Trace 1', 'Trace 2');
enableLegendToggle(lgd);
```

**Notes**

- Requires MATLAB R2016a or newer (support for `ItemHitFcn`).
- Works with lines, patches, and most common plot objects.

---

## extractDocs.m
`Path: src\support\SupportFunctions\extractDocs.m`

**Description:**

Extracts documentation from .m files within a given folder and writes it to a Markdown file. Designed to support ReadTheDocs/Sphinx workflows. Example usage: A section heading is a whole comment line of capitals, with an optional parenthetical, ending in a colon: "INPUT:", "TYPICAL USAGE:", "CONTRACT (all concrete transports must implement):". Requiring the colon to end the line is what keeps SCPI such as FORM:DATA or SYST:ERR? from being read as a heading. DESCRIPTION, INPUT and OUTPUT are rendered as the description paragraph and the two parameter admonitions. Any other heading becomes its own labelled block, so a class that documents a CONTRACT or a SAFETY note keeps that structure instead of having it flattened into the description. USAGE and EXAMPLE blocks are rendered as MATLAB code fences. TODO sections are skipped here because extractTODOs gives them their own page.

- extractDocs('./src/support/AntennaFunctions/', './docs/readthedocs/source/code_antenna.md', 'Antenna Functions')
- extractDocs('./src/support/PAFunctions/', './docs/readthedocs/source/code_amp.md', 'Power Amplifier Functions')
- extractDocs('./src/support/SupportFunctions/', './docs/readthedocs/source/code_support.md', 'Supporting Functions', {'matlab2tikz'})

```{admonition} Input Parameters
:class: tip
- folderPath      - Path to folder containing .m files (recursively searched)
- outFilename     - Path to output .md file
- headerStr       - (Optional) Header/title for the generated Markdown file
- excludedFolders - (Optional) Cell array of subfolders to exclude (by name)
```

```{admonition} Output Parameters
:class: tip
- None
```

---

## extractTODOs.m
`Path: src\support\SupportFunctions\extractTODOs.m`

**Description:**

Extracts TODO comments from .m files within a given folder and writes it to a Markdown file. Designed to support ReadTheDocs/Sphinx workflows. Example usage:

- extractTODOs(pwd+"\src", "./docs/readthedocs/source/TODOs.md")

```{admonition} Input Parameters
:class: tip
- folderPath      - Path to folder containing .m files (recursively searched)
- outFilename     - Path to output .md file
- excludedFolders - (Optional) Cell array of subfolders to exclude (by name)
```

```{admonition} Output Parameters
:class: tip
- None extractTODOs.m: IGNORE
```

---

## getSParam.m
`Path: src\support\SupportFunctions\getSParam.m`

**Description:**

Look up one complex S-parameter vector in a name->complex map, with a clear error if it is missing. Used by the n-port antenna computations (gain, reciprocity, efficiency) which index S-parameters by "Sij" label.

```{admonition} Input Parameters
:class: tip
- S    - containers.Map from "Sij" (char) to a complex vector, as returned by VNAInstCtrl.measureComplexByName.
- name - the S-parameter label to fetch, e.g. "S31" (case-insensitive).
```

```{admonition} Output Parameters
:class: tip
- c    - the complex column vector for that S-parameter.
```

---

## improveAxesAppearance.m
`Path: src\support\SupportFunctions\improveAxesAppearance.m`

**Description:**

This function improves the appearance of UIAxes in MATLAB App Designer. It supports enhancing single or dual Y-axis (yyaxis) plots.

```{admonition} Input Parameters
:class: tip
- axesObj        - Handle to the UIAxes object.
- 'YYAxis'       - Logical (true/false), if the plot uses yyaxis. 'LineThickness'- Scalar > 0, sets line thickness for plotted lines.
```

```{admonition} Output Parameters
:class: tip
- None
```

---

## isNPortWideFile.m
`Path: src\support\SupportFunctions\isNPortWideFile.m`

**Description:**

Detects the compact two-header-row n-port results format so loadData can route it through nportReadWide instead of readtable. Signature: the SECOND line carries the key names (Theta.../Frequency...) while the FIRST line (the S-parameter name row) does not. Legacy wide and the older long single-header format both carry the keys on the FIRST line, so they read false. A metadata block ending in a DATA line (readMeasurementHeader) is skipped first, so the two header rows are the ones after DATA.

```{admonition} Input Parameters
:class: tip
- filename - path to a candidate results file.
```

```{admonition} Output Parameters
:class: tip
- tf - true if the file is the two-header-row n-port format.
```

---

## loadData.m
`Path: src\support\SupportFunctions\loadData.m`

**Description:**

This function loads data from a CSV or Excel file containing a single or sweep PA test measurement, or an Antenna test measurement.

```{admonition} Input Parameters
:class: tip
- RFcomponent  - Either 'PA', 'Antenna', or 'AntennaReference' depending on which type of measurement is being loaded.
- FileName     - The name of the file that will be loaded into the application.
```

```{admonition} Output Parameters
:class: tip
- combinedData - A struct containing all the data from each column of the loaded file.
```

---

## measurementFileCell.m
`Path: src\support\SupportFunctions\measurementFileCell.m`

**Description:**

Builds what saveData writes with writecell: the optional metadata block, a line "DATA", then the table. n-port long/tidy results (Quantity/Value columns) become the compact two-header-row wide layout (nportLongToWide). A plain table with no header keeps saveData's writetable path (writeAsCell = false, C empty), so files without a header are written exactly as before.

```{admonition} Input Parameters
:class: tip
- dataTable - results table.
- header    - (Optional) metadata rows from buildMeasurementHeader ({} for none).
```

```{admonition} Output Parameters
:class: tip
- C           - rectangular cell array to pass to writecell ({} when writeAsCell is false).
- writeAsCell - true when the file must be written with writecell.
```

---

## nportLongToWide.m
`Path: src\support\SupportFunctions\nportLongToWide.m`

**Description:**

Pivots the n-port long/tidy results table into a compact WIDE layout with TWO header rows, returned as a cell array ready for writecell: row 1 (name):     (blank x3)       S12         S12                  S11 row 2 (quantity): Theta (deg) ...  Gain (dBi)  Insertion Loss (dB)  Return Loss (dB) row 3+ (data):    -177 0 500       ...         ...                  ... One row per (Theta, Phi, Frequency) point (instead of one row per quantity), with each (S-parameter, quantity) as its own column. Row 1 names the S-parameter, row 2 the quantity + units. Radiation Efficiency (which has no S-parameter) is named "Port<TxPort>".

```{admonition} Input Parameters
:class: tip
- T - long results table (createNPortResultsTable schema; readable or compact column names accepted).
```

```{admonition} Output Parameters
:class: tip
- C - cell array {2 header rows + N data rows} x M columns.
```

---

## nportReadWide.m
`Path: src\support\SupportFunctions\nportReadWide.m`

**Description:**

Reads the compact two-header-row n-port results format (written by nportLongToWide / saveData) back into the LONG/tidy table the rest of ARES consumes, so loading is transparent to the plots and selectors. Any metadata block above a DATA line is skipped (readMeasurementHeader). Row 1 of the table names each column's S-parameter (blank for the Theta/Phi/Frequency keys, "Port<n>" for radiation efficiency); row 2 names the quantity. Each data column is expanded back into long rows, reconstructing Driven/Receive port and S-parameter from the column name.

```{admonition} Input Parameters
:class: tip
- filename - path to a two-header-row n-port CSV/XLSX.
```

```{admonition} Output Parameters
:class: tip
- T - long table: Thetadeg, Phideg, FrequencyMHz, DrivenPort, ReceivePort, SParameter, Quantity, Value.
```

---

## nportToWideAntenna.m
`Path: src\support\SupportFunctions\nportToWideAntenna.m`

**Description:**

Pivots an n-port long/tidy antenna results table (createNPortResultsTable) into the legacy WIDE shape the 2D/3D radiation-pattern plots expect, for ONE gain path (S-parameter). This lets the existing angle/frequency plots render n-port data without rewriting them. Produced columns (compact legacy names): Thetadeg, Phideg, FrequencyMHz, GaindBi (the pattern: Gain if a reference was present, else Insertion Loss as a relative pattern), AbsoluteGaindBi (= GaindBi), ReturnLossdB (the driven port's return loss for the chosen path). Input column names are matched against both the readable ("Frequency (MHz)") and post-load compact ("FrequencyMHz") forms.

```{admonition} Input Parameters
:class: tip
- data   - the n-port long results table (or struct with those fields).
- sparam - (optional) which gain-path S-parameter to pivot, e.g. "S31". Omitted / "" => the first S-parameter that has Gain rows.
```

```{admonition} Output Parameters
:class: tip
- W - wide table (empty typed table if the quantity/path is absent).
```

---

## portMapFromTable.m
`Path: src\support\SupportFunctions\portMapFromTable.m`

**Description:**

Builds the PortMap the VNA-tab port table describes (inverse of setPortMapTable): Port / Direction / Role from the table's Data, and each reference port's full gain file path + column from its UserData. A table that still carries GainFile + GainColumn columns (the older layout) is read directly.

```{admonition} Input Parameters
:class: tip
- app - ARES application object (needs PortMapTable).
```

```{admonition} Output Parameters
:class: tip
- pm  - PortMap.
```

---

## processAntennaData.m
`Path: src\support\SupportFunctions\processAntennaData.m`

**Description:**

Modular function to handle Antenna Data

---

## processAntennaReferenceData.m
`Path: src\support\SupportFunctions\processAntennaReferenceData.m`

**Description:**

Modular function to handle Antenna Reference Data

---

## processPAData.m
`Path: src\support\SupportFunctions\processPAData.m`

**Description:**

Processes Power Amplifier (PA) measurement data by storing it in the app, extracting PSU channel information, updating voltage selections, and refreshing relevant UI elements. Based on the detected measurement type (CW, Modulated, or Unknown), the function automatically triggers the appropriate plotting routines or displays an error message if the data format is unrecognized. Example usage:

- combinedData = processPAData(app, combinedData)

```{admonition} Input Parameters
:class: tip
- app          - Handle to the app instance containing UI components and data tables.
- combinedData - Table containing PA measurement data. If empty, no processing is performed.
```

```{admonition} Output Parameters
:class: tip
- combinedData - Same as input, returned for consistency. Notes:
- Updates app.PA_DataTable with the provided data.
- Extracts PSU channel numbers and corresponding voltage values from variable names.
- Initializes and updates dropdown selections in the UI.
- Determines PA measurement mode using detectPAMeasurementType and calls the appropriate plotting functions: * "CW"        → plotPASingleMeasurement, plotPASweepMeasurement, plotPADCMeasurement * "Modulated" → plotPAModulatedMeasurement, plotPADCMeasurement * "Unknown"   → Displays error message in UI.
```

---

## readMeasurementHeader.m
`Path: src\support\SupportFunctions\readMeasurementHeader.m`

**Description:**

Reads the metadata block at the top of an ARES results file (written by saveData from buildMeasurementHeader). The block ends at a line whose first field is exactly "DATA"; the measurement table starts on the next line. Files without a DATA line (everything saved before the header existed) return nHeaderLines = 0 and load exactly as before.

```{admonition} Input Parameters
:class: tip
- filename     - path to a .csv / .xls / .xlsx results file.
```

```{admonition} Output Parameters
:class: tip
- meta         - struct of the header settings, keyed by a valid-name form of each label (e.g. meta.AntennaSpacingm), with numbers converted where possible. meta.PortMap is the PortMap rebuilt from the PORT MAP rows ([] if none). Empty struct if no header.
- nHeaderLines - number of lines before the table, including the DATA line (0 = no header).
- lines        - the first lines of the file as strings (CSV fields joined by commas for spreadsheets), so callers can read the table's own header rows without reopening.
```

---

## readMeasurementTable.m
`Path: src\support\SupportFunctions\readMeasurementTable.m`

**Description:**

Reads a single-header-row ARES results table (legacy 2-port antenna data, reference gain files), skipping the metadata block and its DATA line if the file has one (see readMeasurementHeader). Files without a header are read exactly as before: readtable(filename, 'Delimiter', ',').

```{admonition} Input Parameters
:class: tip
- filename - path to the results file.
```

```{admonition} Output Parameters
:class: tip
- T        - the measurement table (readtable's default variable naming).
- meta     - header settings from readMeasurementHeader (empty struct if none).
```

---

## readReferenceGainFile.m
`Path: src\support\SupportFunctions\readReferenceGainFile.m`

**Description:**

Reads a reference-antenna gain curve from an ARES measurement CSV (the same format ARES writes when measuring). Because one file may hold several gain columns (e.g. Gain (dBi) and Absolute Gain (dBi), or several antennas), the caller selects WHICH column is the reference gain. The gain is taken at boresight (Theta = 0, Phi = 0) when angle columns are present, and returned as a function of frequency.

```{admonition} Input Parameters
:class: tip
- fileName   - path to the ARES CSV.
- columnName - (optional) which gain column to use, e.g. "Gain (dBi)". Matched case-insensitively and ignoring spaces/parentheses (so "Gain (dBi)" and "GaindBi" are equivalent). If omitted, gaindBi is returned empty and `columns` lists the choices so a UI can offer them.
```

```{admonition} Output Parameters
:class: tip
- freqHz  - reference frequencies (Hz), column vector.
- gaindBi - selected reference gain (dBi), column vector ([] if no column was requested).
- columns - string array of the selectable gain-column names in the file.
- returnLossdB - boresight "Return Loss (dB)" at the same frequencies (NaN if the file has no such column); used for plotting.
```

---

## saveData.m
`Path: src\support\SupportFunctions\saveData.m`

**Description:**

This function saves test data to either a CSV or Excel (.xlsx) file, depending on size and user selection. If the data exceeds Excel's row/column limits, only the CSV option is offered.

```{admonition} Input Parameters
:class: tip
- combinedData  - Either a table or a cell array of measurement vectors (e.g., {frequency, gain, ...}).
- combinedNames - Cell array of variable names corresponding to the data (e.g., {'Frequency (Hz)', 'Gain (dB)', ...}).
- header        - (Optional) metadata rows (cell array, from buildMeasurementHeader). When given, they are written first, then a line "DATA", then the table, so readMeasurementHeader can find where the data starts.
```

```{admonition} Output Parameters
:class: tip
- fullFilename  - Full path to the saved file, or an empty string if the user cancels the save dialog.
```

---

## selectNPortSeries.m
`Path: src\support\SupportFunctions\selectNPortSeries.m`

**Description:**

Selects plottable series from an n-port long/tidy results table (createNPortResultsTable). Filters by quantity, optionally restricts to boresight (Theta=0, Phi=0), and splits the result into one series per (Driven Port, Receive Port) so each can be drawn as its own line of Value vs Frequency, labelled by its S-parameter. Column names are matched against BOTH the readable form ("Frequency (MHz)") and the compact post-load form ("FrequencyMHz"), so it works whether the table came straight from the measurement or was reloaded from a saved CSV.

```{admonition} Input Parameters
:class: tip
- data        - the long results table (or struct with those fields).
- quantity    - quantity to plot, e.g. "Gain (dBi)".
- atBoresight - (optional, default true) restrict to Theta=0 & Phi=0.
```

```{admonition} Output Parameters
:class: tip
- series - struct array, one per line, with fields: Label (legend text), FreqMHz (vector), Value (vector), DrivenPort, ReceivePort.
```

---

## setPortMapTable.m
`Path: src\support\SupportFunctions\setPortMapTable.m`

**Description:**

Shows a PortMap in the VNA-tab port table. The table is narrow, so it shows Port | Direction | Role | Gain File with only the gain file's NAME; the full path and the chosen gain column for each reference port are kept in PortMapTable.UserData (struct array Port/File/Column). portMapFromTable reads both back.

```{admonition} Input Parameters
:class: tip
- app - ARES application object (needs PortMapTable).
- pm  - PortMap to show.
```

```{admonition} Output Parameters
:class: tip
- None (updates app.PortMapTable and the gain summary under it).
```

---

## setupContextMenuFor3DPlot.m
`Path: src\support\SupportFunctions\setupContextMenuFor3DPlot.m`

**Description:**

This function sets up a right-click context menu for the 3D radiation pattern plot, allowing the user to export the visualization to image formats (PNG and JPG). This is particularly useful because plots rendered using the Antenna Toolbox may have limited export options or reduced visual quality by default.

```{admonition} Input Parameters
:class: tip
- app - Application object containing the 3D plot handle and export logic.
```

```{admonition} Output Parameters
:class: tip
- None
```

---

## string2table.m
`Path: src\support\SupportFunctions\string2table.m`

**Description:**

This function reconstructs a MATLAB table from a string formatted by the `tableToString` function. The input string contains rows enclosed in curly braces `{}` with elements separated by semicolons `;`. The function parses this string, splits it into rows and columns, and returns a MATLAB table. If all elements of the parsed data are numeric, they are converted to numeric values; otherwise, the output remains as text. Generic column names (`Col1`, `Col2`, ..., `ColM`) are assigned automatically since the original variable names are not stored in the string.

```{admonition} Input Parameters
:class: tip
- str - A character array or string scalar representing table data in the format: {col11;col12;...;col1M}{col21;col22;...;col2M}...{colN1;colN2;...;colNM} where N is the number of rows and M is the number of columns.
```

```{admonition} Output Parameters
:class: tip
- T   - A MATLAB table reconstructed from the input string. Column names are automatically assigned as 'Col1', 'Col2', ..., 'ColM'. Data types are automatically detected and converted to numeric if all values are numeric; otherwise, data is returned as text.
```

**Example**

```matlab
s = '{1;3;A}{2;4;B}';
T = string2table(s);
T =
  Col1    Col2    Col3
   1       3       'A'
   2       4       'B'
```

**Notes**

- The function does not preserve original variable names (can be extended if needed).
- Handles arbitrary table sizes.
- Optimized for performance using regular expressions and vectorized operations.

---

## table2string.m
`Path: src\support\SupportFunctions\table2string.m`

**Description:**

This function converts a MATLAB table of any size (N-by-M) into a single formatted string representation. Each row of the table is enclosed in curly braces `{}` and the elements within a row are separated by semicolons `;`. The rows are concatenated together without spaces. This format is useful for serializing table data into a compact, structured string that can be stored, transmitted, or embedded into text-based files or databases. The function works with both numeric and string data types. All elements are converted to string form internally. Mixed data types are preserved as text in the output string. The function uses vectorized operations for efficiency and scales well for large tables.

```{admonition} Input Parameters
:class: tip
- T  - MATLAB table of size N-by-M containing numeric, string, or mixed data types. There is no restriction on the number of rows (N) or columns (M).
```

```{admonition} Output Parameters
:class: tip
- str - A single string representing the entire table. Each row of the table is formatted as: {col1;col2;col3;...;colM}, and all rows are concatenated together as: {row1}{row2}{row3}...{rowN}
```

**Example**

```matlab
T = table([1;2], [3;4], {'A';'B'}, 'VariableNames', {'X','Y','Z'});
s = tableToString(T);
s = '{1;3;A}{2;4;B}'
```

**Notes**

- Handles arbitrary table sizes.
- Preserves original data as strings.
- Optimized for speed using column-wise and vectorized operations.

---

## updateColorOrder.m
`Path: src\support\SupportFunctions\updateColorOrder.m`

**Description:**

This function updates the colororder of UIAxes in MATLAB App Designer. Color order is primarily used on line plots (rectangular and polar axes)

```{admonition} Input Parameters
:class: tip
- app             - MATLAB app which contains the UIAxes
```

```{admonition} Output Parameters
:class: tip
- None
```

---

## updateColormap.m
`Path: src\support\SupportFunctions\updateColormap.m`

**Description:**

This function updates the colormaps of UIAxes in MATLAB App Designer. Colormaps are primarily used on 3D surfaces.

```{admonition} Input Parameters
:class: tip
- app             - MATLAB app which contains the UIAxes
```

```{admonition} Output Parameters
:class: tip
- None
```

---

## updatePortMapGainSummary.m
`Path: src\support\SupportFunctions\updatePortMapGainSummary.m`

**Description:**

Keeps the port table's gain files in step with its Role column and refreshes the summary under the table. A gain file only belongs to a Reference port, so files on rows that are no longer Reference are dropped. The summary lists every reference port's full gain source, since the table only has room for the file name.

```{admonition} Input Parameters
:class: tip
- app - ARES application object (PortMapTable, and PortMapGainLabel if the app has it).
```

```{admonition} Output Parameters
:class: tip
- None.
```

---

## waitForInstrument.m
`Path: src\support\SupportFunctions\waitForInstrument.m`

**Description:**

The function waits for a connected instrument to complete its current operation by polling its status using the `*OPC?` SCPI query. This ensures that subsequent operations only proceed once the instrument is ready. The function enforces a timeout (default 15 seconds). The function:

- Starts a timer.
- Continuously queries instrument status via '*OPC?'.
- Waits between queries using appdefined delay.
- Exits if instrument reports ready (status == 1) or timeout is exceeded.

```{admonition} Input Parameters
:class: tip
- app        - Application object that provides the delay setting between polls.
- Instrument - VISA-compatible instrument object supporting '*OPC?' queries.
```

```{admonition} Output Parameters
:class: tip
- None
```

