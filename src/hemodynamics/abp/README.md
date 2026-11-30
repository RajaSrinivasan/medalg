# Hemodynamics.ABP

**Package:** `Medalg.Hemodynamics.ABP`

Arterial blood-pressure beat detection and per-beat pressures.

## Planned algorithms

### ABP onset — Zong et al. 2003 (`wabp`) — P0

Windowed weighted slope-sum, adaptive threshold, refractory period.
Designed for adult ABP at **125 Hz**.

- Paper: https://www.cinc.org/Proceedings/2003/pdf/259.pdf
- Code: https://physionet.org/files/wfdb/10.7.0/app/wabp.c and
  https://physionet.org/files/cardiac-output/1.0.0/code/2analyze/wabp.m
- Guide: https://www.physionet.org/physiotools/wag/wabp-1.htm
- In: ABP (mmHg). Out: onset sample index.
- Validation: MIT-BIH Polysomnographic, 99.31% of 368,364 ECG-annotated
  beats; onset error ≤20 ms on 96.41% of 39,848 reference beats.
- **fs:** min 100 Hz (scale the 16-sample / 128 ms window); recommended
  125 Hz. Refuse below 80 Hz. Degrade 80–124 Hz (scaled window + flag).
  At CHARIS 50 Hz, refuse or only a clearly flagged experimental path —
  the onset quantum is already 20 ms, the Zong tolerance.

### Per-beat SBP, DBP, MAP, pulse pressure, HR — P0

Local maximum / minimum and mean between onsets; HR from the onset
interval. Same path as PhysioNet `abpfeature.m`.

- **fs:** min 60 Hz; recommended 125 Hz. Refuse below 50 Hz. Degrade
  50–99 Hz (CHARIS 50 Hz may produce pressures with a flag, not a
  notation-quality contour).

### dP/dt max — P0

Maximum upstroke derivative. Rate-sensitive because differentiation
amplifies quantization.

- **fs:** min 100 Hz; recommended 250–500 Hz. Not available below 100 Hz.
  Degrade (smoothed derivative + flag) at 100–249 Hz, including MIMIC
  125 Hz.

### Dicrotic notch — P1, **optional / conditional**

Li et al. 2009 automatic delineator (onset, systolic peak, dicrotic notch),
DOI https://doi.org/10.1016/j.bspc.2009.06.002. The incisura is a short
(about 20–60 ms) feature. It is **not always available**.

- Run only when `fs` and jSQI both allow it.
- **fs:** not available below 100 Hz (CHARIS 50 Hz: always NA).
  At 100–249 Hz, including MIMIC 125 Hz: optional degrade
  (interpolate, low confidence); callers may still skip it.
  Recommended 250–500 Hz (Fantasia 250 Hz, VitalDB arterial often 500 Hz).
- If the notch is NA, LVET and AIx are NA as well. SBP/DBP/HR must still
  be returned.

### Aboy et al. 2005 systolic / percussion peak — P2

Filter bank + PSD heart-rate estimate. Author PDF:
https://www.mateoaboy.com/f5/page16/files/Aboy.05.pdf
(Se 99.36%, +P 98.43% on 42,539 PICU beats). Aboy reported 125 Hz as
adequate for contour analysis without arrhythmia. Min 100 Hz, recommended
125 Hz. No well-known open reference implementation.

### LVET / systolic time intervals — P1

LVET = onset to dicrotic notch (follows the notch policy). PEP needs ECG
Q or R to ABP onset (onset-rate policy). Recommended 250–500 Hz.

### Augmentation index — P2

(P2−P1)/PP after an inflection point. **Min 250 Hz, recommended 500 Hz.
Not available below 250 Hz** (do not report AIx on MIMIC 125 Hz).
