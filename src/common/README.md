# Common

**Package:** `Medalg.Common`

Shared primitives used by every modality: filters, peak and onset helpers,
interpolation, resampling, sliding windows, and the **sampling-rate gate**.

## Sampling-rate gate

Planned entry helper: given `fs`, a documented minimum, and a recommended
rate, return one of `Refuse`, `Degrade`, or `Not_Available`, plus a
confidence flag. Degrade paths resample or interpolate and must record that
they did so. This is not optional for rate-sensitive callers (dicrotic
notch, dP/dt max, PTT/PAT, AIx, ejection duration, QT/ST fine timing, HRV
frequency-domain interpolation).

Typical dataset rates are tabulated in the crate README (MIMIC 125 Hz,
VitalDB 62.5–500 Hz, CHARIS 50 Hz, Fantasia 250 Hz, PTT-PPG 500 Hz).

## Planned utilities

- Resample and interpolate (linear / cubic), with an "interpolated" flag
- Windowing and overlap
- Simple peak and zero-crossing helpers (building blocks, not clinical
  detectors)

**Min / recommended fs:** not applicable to the gate itself; resampling
needs a defined source and target rate.

Maps to parts of `neurokit2.signal`.
