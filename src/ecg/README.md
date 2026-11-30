# ECG

**Package:** `Medalg.ECG`

NeuroKit-style ECG clean, R-peak detection, delineation, and heart rate.
QT correction, ST measurements, and AF detectors live under `cardio/`.

## Sampling rates

| Use | Min Hz | Recommended Hz | Below min |
| --- | --- | --- | --- |
| R-peaks / HR | 128 | 250–500 | refuse &lt;100; degrade 100–127 (interpolate peak time) |
| Delineation (P/QRS/T) | 250 | 500 | degrade 125–249; refuse &lt;125 |

Fantasia, QTDB, AFDB are 250 Hz; Challenge 2017 is often 300 Hz; MIMIC ECG
is often 125 Hz (degraded delineation). CHARIS ECG at 50 Hz is below the
delineation minimum.

Maps to `neurokit2.ecg`.
