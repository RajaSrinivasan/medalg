# HRV

**Package:** `Medalg.HRV`

Time-domain, frequency-domain, and nonlinear heart-rate variability.

## Sampling rates

R-peaks should come from ECG (or from ABP/PPG when that is the only pulse
source) that already passed the peak-detector gate.

| Use | Min Hz | Recommended Hz | Below min |
| --- | --- | --- | --- |
| Time-domain HRV from RR | 128 (ECG used to get RR) | 250–500 | degrade 128–249; refuse ECG &lt;100 |
| Frequency-domain HRV | same, then interpolate NN (Task Force 1996, often to 4 Hz) | 250–500 ECG | interpolate NN and set a confidence flag; do not pretend a 50 Hz ECG is a 4 Hz tachogram issue only |

CHARIS (50 Hz ECG) is below the ECG minimum for high-quality HRV.

Maps to `neurokit2.hrv`.
