# PPG

**Package:** `Medalg.PPG`

PPG cleaning, beat detection, and quality. Cuffless-BP morphology lives in
`hemodynamics/ppg_bp`.

## Planned algorithms

- Elgendi 2013-style systolic peak detection
- A baseline from [ppg-beats](https://github.com/peterhcharlton/ppg-beats)
  (Charlton et al., Physiol Meas 2022,
  [IOP](https://iopscience.iop.org/article/10.1088/1361-6579/ac826d))
- Later fiducials inspired by [pyPPG](https://github.com/godamartonaron/GODA_pyPPG)
  ([Goda et al. 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC11003363/))

## Sampling rates

| Use | Min Hz | Recommended Hz | Below min |
| --- | --- | --- | --- |
| Beats / HR | 25 | 125 | refuse &lt;25; degrade 25–49 |
| Morphological fiducials (notch-like) | 100 | 250–500 | not available &lt;100 |

MIMIC PLETH is typically 125 Hz (beats OK, notch-like features degraded).
PTT-PPG stores PPG at 500 Hz. VitalDB PPG tracks vary.

Maps to `neurokit2.ppg`.
