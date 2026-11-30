--  Medalg.Common
--
--  Shared primitives: filters, peak and onset helpers, interpolation,
--  resampling, and analysis windows.
--
--  Sampling-rate policy (every rate-sensitive algorithm calls this):
--  check fs at entry against the algorithm's documented minimum and
--  recommended rates. Then either
--    * refuse (input is below a hard minimum),
--    * degrade (resample or interpolate, and set a confidence flag), or
--    * return a "not available" result with a quality flag
--  (used when a feature is optional, notably the dicrotic notch).
--  Planned helpers live here so Hemodynamics, Cardio, and HRV share one
--  gate. No algorithm bodies in this skeleton.

package Medalg.Common is

end Medalg.Common;
