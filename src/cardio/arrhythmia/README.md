# Cardio.Arrhythmia

**Package:** `Medalg.Cardio.Arrhythmia`

- RR-irregularity scores (CV, RMSSD, Shannon entropy, Poincaré)
- Tateno–Glass style RR / ΔRR detectors
- Lake–Moorman COSEn (coefficient of sample entropy)
- Optional later use of [Challenge 2017](https://physionet.org/content/challenge-2017/1.0.0/)
  labeled short leads
- Ectopic beat correction of the RR series (HRV Task Force / Lipponen)

Validation: [AFDB](https://physionet.org/content/afdb/1.0.0/) and
[NSRDB](https://physionet.org/content/nsrdb/1.0.0/), both **250 Hz**.

## Sampling rates

If RR already exists, the detectors are almost rate-agnostic. If R-peaks
are computed from ECG: min 128 Hz, recommended 250 Hz; refuse ECG below
100 Hz. Priority P1.
