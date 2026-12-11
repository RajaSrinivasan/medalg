# medalg

Ada library of physiologic signal algorithms: NeuroKit-like ECG, PPG, and HRV,
plus a hemodynamic and cardio set that NeuroKit2 does not cover well.

The public API is **sample arrays plus a sampling rate** (and units or quality
flags). This crate does **not** depend on
[meddb](https://github.com/RajaSrinivasan/meddb) or on any waveform
file-format binding. meddb is a consumer: it reads recordings, calls medalg,
and can overlay detections in `MeddbPlots`.

License: MIT, the same license meddb declares. Myokit is out of scope.

The algorithm inventory, sampling-rate gates, phases, CI, and Alire
publishing steps are in [PLAN.md](PLAN.md). Phase A is implemented in
`Medalg.Common`: the sampling-rate gate (including the optional dicrotic
notch), linear and cubic resampling, overlapping windows, peak and
zero-crossing helpers, and a moving-average filter. Later phases are
still package specifications. This crate still does not read waveform
files; NeuroKit2 parity fixtures live under `tests/` and are produced by
`scripts/generate_nk_references.py`.

Proposed GitHub repository: `RajaSrinivasan/medalg`. Alire crate: `medalg`.
Packages: `Medalg.Hemodynamics.ABP`, and so on.

## Why one crate

- Algorithms share filters, peaks, resampling, windows, and a single
  sampling-rate gate in `Medalg.Common`
- The first wave has no extra C dependencies
- One Alire crate is enough; split later only if a modality grows a heavy
  dependency

## Directory tree

```
medalg/
  README.md
  LICENSE
  PLAN.md
  alire.toml
  medalg.gpr
  plots/README.md                  # marker JSON contract; MeddbPlots stays in meddb
  src/
    medalg.ads/.adb                # root; Tree_Version only
    common/          # filters, peaks, interpolation, resampling, windows, fs gate
    signal/          # NeuroKit-like signal utilities on top of Common
    ecg/             # clean, R-peaks, delineation
    ppg/             # clean, beats, quality (not cuffless BP)
    rsp/ eda/ emg/ eog/ eeg/
    hrv/
    complexity/
    epochs/ events/
    hemodynamics/
      abp/           # onset, SBP/DBP/MAP/PP, HR, notch, dP/dt
      ppg_bp/        # cuffless-BP morphological features
      ptt_pwv/       # PAT, PTT, PWV
      cardiac_output/# pulse-contour CO / SV
      brs/           # baroreflex and BP variability
      sqi/           # jSQI, later wSQI and PPG SQI
    cardio/
      qt/            # QTc formulas
      st/            # J-point, ST amplitude and slope
      arrhythmia/    # AF / RR-irregularity, ectopic correction
```

## Sampling-rate policy

The dicrotic notch, and other high-frequency morphology, needs a higher
sampling rate than many ICU waveforms provide. Every algorithm has a
documented minimum and recommended `fs` in PLAN.md. Rate-sensitive entry
points must check `fs` at entry and then refuse, degrade (resample or
interpolate, with a confidence flag), or return not available with a quality
flag.

The **dicrotic notch is optional**. It is also gated on beat quality (jSQI).
At CHARIS 50 Hz it is not available. At MIMIC-like 125 Hz it may run only as
a degraded, low-confidence path when jSQI is good. Callers that need SBP,
DBP, or HR must still succeed when the notch is omitted.

## Julia overlay

`MeddbPlots` and the format scripts stay in meddb. This crate defines the
marker JSON contract in [plots/README.md](plots/README.md). meddb should add
`overlays=` to `plot_recording` and `--markers` on the format scripts.

## Build

```bash
alr toolchain --select gnat_external
alr toolchain --select gprbuild=18.0
alr build                      # or: gprbuild -p -P medalg.gpr
```

CI (`.github/workflows/ci.yml`) installs Alire 2.1.0, runs `alr build`
and `gprbuild -p -P medalg.gpr`, then builds and runs the Phase A tests.
It also re-runs the NeuroKit2 reference script in `--check` mode.
Cubic series are compared at the tolerance written in each file, because
the same SciPy wheel is not bit-identical across CPUs. The other
reference files are compared byte for byte. The Ada tests still read the
committed files.
