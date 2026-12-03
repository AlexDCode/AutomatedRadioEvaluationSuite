# TODO Items

---

## resetLinearSlider.m
`Path: src\support\AntennaFunctions\resetLinearSlider.m`

- TODO: Convert script into function and call from the app to reset the slider Use the InstrumentFactory

---

## SCPIInstrument.m
`Path: src\support\InstrumentControl\SCPIInstrument.m`

- TODO: Add to the log which instrument each legacy call came from Counts are keyed by method alone so a report cannot say whether the remaining shim calls are on the VNA the PSU or the slider

---

## measureModulated.m
`Path: src\support\PAFunctions\measureModulated.m`

- TODO: The calibration for channel power measurements assumes a narrowband device where the losses of the signal bandwidth can be approximated to the center frequency

---

## runPAMeasurement.m
`Path: src\support\PAFunctions\runPAMeasurement.m`

- TODO: Verify if gate PSU data is saved to results table in individual PSU channel columns

---

## captureAppScreenshots.m
`Path: src\support\SupportFunctions\captureAppScreenshots.m`

- TODO: The MOD, 3D radiation pattern and multi-port tabs still show empty plots: data/ has no modulated PA file, no antenna file with more than one phi cut, and no n-port antenna file. Add one of each to data/ and load it in loadExamples_ below.

---

## extractDocs.m
`Path: src\support\SupportFunctions\extractDocs.m`

- MATLAB code fences TODO sections are skipped here because extractTODOs gives them their own page
- extractTODOs gives these their own page skip them here

