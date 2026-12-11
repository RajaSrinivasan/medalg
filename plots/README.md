# Marker JSON contract for MeddbPlots overlays

This repository owns the **marker JSON schema**. The interactive plotter
itself stays in meddb (`julia/src/MeddbPlots.jl` and `julia/scripts/plot_*.jl`).
Algorithm detections should appear on those existing format plots, not in a
second viewer.

## How format plots work in meddb

`MeddbPlots` is meddb's shared framework. Each format script calls the
matching Ada CLI (`--export` of CSV + JSON) and then `plot_recording`.
The HTML is self-contained
Plotly: pan/zoom, channel checkboxes, an overview strip, annotation
diamonds and duration bands, and min/max decimation.

Do not parse native files in Julia. The same rule applies to algorithm
overlays: Ada (or a later CLI) writes a marker file; Julia only loads it.

## Planned API

Extend `plot_recording` with an `overlays` keyword (default empty). Format
scripts gain an optional `--markers FILE` that is merged after
`load_export`.

A later helper, for example `julia/scripts/plot_with_markers.jl`, would be
a thin wrapper: `plot_wfdb.jl` (or another format script) plus `--markers`.

### Marker file (planned JSON)

```json
{
  "source": "Medalg.Hemodynamics.ABP",
  "sampling_rate_hz": 125,
  "quality": "degraded",
  "notes": ["dicrotic notch not available: fs=125 Hz, low confidence"],
  "markers": [
    {"t_s": 1.20, "kind": "r_peak", "channel": "ECG"},
    {"t_s": 1.23, "kind": "onset", "channel": "ABP", "y": 72.0},
    {"t_s": 1.31, "kind": "systolic", "channel": "ABP", "y": 128.0},
    {"t_s": 1.55, "kind": "diastolic", "channel": "ABP", "y": 70.0}
  ],
  "series": [
    {"name": "HR", "units": "bpm", "t_s": [1.23], "y": [72.0]}
  ],
  "bands": [
    {"start_s": 10.0, "end_s": 25.0, "kind": "af", "label": "AF"}
  ]
}
```

Kinds to support first: `r_peak`, `onset`, `systolic`, `diastolic`,
`dicrotic` (only when the algorithm actually returned a notch), `qrs`,
`t_end`, `j_point`, and HRV beat times. Markers omitted because of the
sampling-rate gate (notch at 50 Hz, or a low-confidence 125 Hz notch that
was declined) stay out of `markers` and are mentioned in `notes` / the
plot status line.

A gate may emit this document with `markers` empty. Phase A does that
for the dicrotic notch (`Medalg.Common.Write_Notch_Marker_JSON`). The
`quality` value is `refused`, `degraded`, `enabled`, or `not_available`.
No `kind` is written unless an algorithm returned that event.

No plot implementation is included in this skeleton.
