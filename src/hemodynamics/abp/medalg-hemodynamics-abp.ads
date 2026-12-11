--  Medalg.Hemodynamics.ABP
--
--  Arterial pressure onset, systolic and diastolic peaks, dicrotic notch,
--  per-beat pressures, heart rate from ABP, and dP/dt max.
--
--  The dicrotic notch is optional and conditional on sampling rate and
--  beat quality (jSQI). At MIMIC-like 125 Hz it may run in a degraded
--  (interpolated, low-confidence) mode; at CHARIS 50 Hz it must return
--  "not available". The decision is Medalg.Common.Notch_Gate. This
--  package does not delineate a notch yet (Phase C) and still has no
--  onset or pressure bodies (Phase B). See this directory's README.md.

package Medalg.Hemodynamics.ABP is

end Medalg.Hemodynamics.ABP;
