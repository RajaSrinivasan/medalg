# Hemodynamics

**Package:** `Medalg.Hemodynamics`

This set is the main addition beyond NeuroKit2: arterial and PPG
blood-pressure analysis, transit times, pulse-contour cardiac output,
baroreflex, and BP signal quality.

Child packages: `ABP`, `PPG_BP`, `PTT_PWV`, `Cardiac_Output`, `BRS`, `SQI`.

All children must honor the crate sampling-rate policy. The dicrotic notch
and anything derived from it (LVET, AIx, some contour methods) are
optional when `fs` or jSQI is insufficient. See the crate README for the
dataset rate table (MIMIC 125 Hz, VitalDB up to 500 Hz, CHARIS 50 Hz).
