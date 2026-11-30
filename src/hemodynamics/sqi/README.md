# Hemodynamics.SQI

**Package:** `Medalg.Hemodynamics.SQI`

### jSQI / SAI — Sun et al. 2006 — P0

Binary per-beat abnormality flags (physiologic bounds on P, MAP, HR, PP;
beat-to-beat jumps; noise from mean negative dP).

- Paper: https://cinc.org/archives/2006/pdf/0013.pdf
- Code: https://physionet.org/files/cardiac-output/1.0.0/code/2analyze/jSQI.m
- In: `abpfeature` matrix, onsets, ABP at the toolbox's 125 Hz convention.
- Out: 10-column beat quality (column 1 is the OR of 2–10) and the
  fraction of good beats.
- **fs:** min 100 Hz; recommended 125 Hz (thresholds such as a 62.5-sample
  period jump are 0.5 s at 125 Hz and must be scaled). Refuse below 50 Hz.

### PPG SQI (skewness) — P1

Elgendi and later BP-Benchmark practice. Min 25 Hz; recommended 125 Hz.

### wSQI — P2

Fuzzy ABP quality (Li / Clifford). Min 100 Hz; recommended 125 Hz.
