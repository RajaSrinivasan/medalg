# Cardio.QT

**Package:** `Medalg.Cardio.QT`

QTc formulas applied to already delineated QT and RR:

- Bazett: QT / √RR
- Fridericia: QT / RR^(1/3)
- Framingham: QT + 154·(1−RR) with RR in seconds
- Hodges: QT + 1.75·(HR − 60)

Validation set: [QT Database](https://physionet.org/content/qtdb/1.0.0/)
at **250 Hz**.

## Sampling rates

The formulas are rate-agnostic once QT and RR exist. Measuring QT is not.

| fs of the ECG | Action |
| --- | --- |
| &lt;125 Hz | Refuse QT timing (CHARIS 50 Hz: not for QTc) |
| 125–249 Hz (including many MIMIC ECG) | Degrade: interpolate fiducials, flag confidence |
| 250 Hz | Minimum for reported QTc (QTDB) |
| 500 Hz | Recommended |

Priority P1. Effort S.
