# Common

**Package:** `Medalg.Common`

Shared primitives used by every modality: the sampling-rate gate, linear
and cubic resampling, overlapping windows, peak and zero-crossing helpers,
and a moving-average filter.

## Sampling-rate gate

`Sampling_Gate (FS, Minimum, Recommended)` returns `Refuse` below the
minimum, `Degrade` (low confidence) until the recommended rate, and
`Enable` at or above it. A non-positive `FS` is `Refuse`.

`Notch_Gate (FS, JSQI_Acceptable)` is the dicrotic-notch policy:

- below 100 Hz, including CHARIS 50 Hz: `Not_Available`, even when jSQI
  is acceptable
- 100 Hz up to but not including 250 Hz: `Degrade` and low confidence
  only when jSQI is acceptable; otherwise `Not_Available`
- at or above 250 Hz: `Enable` only when jSQI is acceptable

`Write_Notch_Marker_JSON` records that decision. `markers` is empty and
no `kind` is emitted. SBP, DBP, and HR are not computed here; they are
Phase B and must still be available when the notch is omitted.

jSQI itself is Phase B. Callers pass the beat flag in.

## Resample

`Resample` changes `FS` to a target rate. Linear matches NeuroKit2
`signal_resample(..., method="numpy")`. Cubic matches
`signal_interpolate(..., method="cubic")` (not-a-knot spline). Fewer than
four samples use the SciPy not-a-knot special cases, because NeuroKit's
cubic interpolator rejects those lengths. `Interpolated` is true only
when the rounded length actually changes.

## Windows, peaks, zeros

`Windows` returns full frames only. `Find_Peaks` follows NeuroKit2
`signal_findpeaks` (local maxima, prominence, half-prominence width,
nearest troughs). It is a building block, not an R-peak detector.
`Zero_Crossings` reports rising and falling zeros. NeuroKit2 has no
direct zero-crossing entry point, so that helper is checked on a
synthetic series.

## Moving average

`Moving_Average` is the zero-phase boxcar behind NeuroKit2
`signal_filter(..., method="powerline")`. `Band_Filter` sizes the boxcar
as `floor(FS / cutoff)` and refuses when `FS` is at or below twice the
highest cutoff. Between twice and four times the cutoff the result is
`Degrade`; the samples are still filtered at the caller's rate.
Resampling up to the recommended rate is a separate `Resample` call.
Butterworth is not implemented.

## Validation

`scripts/generate_nk_references.py` (NeuroKit2 0.2.12) writes
`tests/fixtures` and `tests/reference`. Absolute tolerances in
`tests/src/medalg_tests.adb`:

- linear resample: 1e-8
- cubic resample: 1e-6
- moving average: 1e-8
- peak index, onset, and right trough: exact
- prominence and width: 1e-6

The public series is MIT-BIH record 100, MLII, first 10 seconds
(PhysioNet mitdb 1.0.0), used as a sample array for `signal_findpeaks`
and `signal_resample`. That comparison is not an `ecg_peaks` score.
CI rebuilds the references with the pinned toolchain in
`scripts/requirements-nk.txt`. Series that state `tolerance_abs` are
compared at that tolerance. Cubic interpolation goes through OpenBLAS,
which selects a kernel for the host CPU, so those files are not
bit-identical across machines. The Ada tests still read the committed
files.
