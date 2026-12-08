# medalg plan

Inventory and implementation plan for every algorithm in this crate:
NeuroKit2-derived modules, the hemodynamic set, and the cardio set.
This is a plan only; there are no algorithm implementations in the skeleton.

Myokit is out of scope. The public API is sample arrays plus a sampling
rate (`fs`), with units and quality or confidence flags. medalg does not
read WFDB, EDF, or any other file format. meddb (and later other programs,
including constrained targets) feed channels in and, when plotting, consume
the marker JSON described in `plots/README.md`.

Raja chose a separate repository, `RajaSrinivasan/medalg`, rather than
`crates/meddb_algorithms` inside meddb.

## Principles

1. One Alire crate, packages `Medalg.*`.
2. Every rate-sensitive entry point checks `fs` and then **refuses**,
   **degrades** (resample or interpolate, plus a confidence flag), or
   returns **not available** with a quality flag.
3. The **dicrotic notch is optional**. It also requires adequate jSQI.
   SBP, DBP, and HR must still be returned when the notch is omitted.
4. NeuroKit2 parity tests compare Ada output to NeuroKit2 on shared
   fixtures where a NeuroKit function exists; otherwise the cell is "n/a".
5. Julia overlays are produced as marker JSON; `MeddbPlots` stays in meddb.

### Sampling-rate basis

- Full-waveform ABP is treated as ≥100 Hz; <100 Hz is low frequency
  ([PMC12491656](https://pmc.ncbi.nlm.nih.gov/articles/PMC12491656/),
  citing ~120 Hz 20th-harmonic guidance and Aboy et al. 2005 at 125 Hz).
- Zong 2003 `wabp` and Sun 2009 cardiac-output comparison are specified or
  validated at 125 Hz (typical MIMIC).
- The dicrotic incisura lasts roughly 20–60 ms: CHARIS at 50 Hz cannot
  resolve it; 125 Hz is marginal; 250–500 Hz is recommended
  (Fantasia 250 Hz, VitalDB arterial often 500 Hz, PTT-PPG stored ECG/PPG
  500 Hz).

## Phases

| Phase | Goal | Acceptance highlight |
| --- | --- | --- |
| A | `Medalg.Common`: fs gate, resample, interpolate, windows, peak helpers | Gate tests: 50 Hz notch NA, 125 Hz degrade+flag, ≥250 Hz enable when SQI allows |
| B | First clinical wave: wabp onset, SBP/DBP/MAP/PP/HR, jSQI, dP/dt max, PPG beats, ECG R-peaks | Open WFDB arrays (slpdb, Fantasia, CHARIS as the negative case). Overlay kinds `onset`, `systolic`, `diastolic`, `r_peak` |
| C | Optional notch, Liljestrand–Zander CO, PAT/PTT, QTc, AF / RR-irregularity, ectopic correction, ECG delineation | Notch omitted cleanly when fs or jSQI fails; QTc four formulas; marker kinds `dicrotic`, `t_end`, `j_point` as applicable |
| D | HRV, RSP, EDA, remaining CO estimators, BRS, ST, PPG SQI | Frequency-domain HRV interpolates NN (often to 4 Hz) and flags it |
| E | AIx, Modelflow, cuffless-BP features, wSQI, Aboy 2005, complexity, EEG/EMG/EOG, epochs/events | AIx not reported below 250 Hz |

## Crate-level acceptance

- [x] `alr build` and `gprbuild -p -P medalg.gpr` succeed on Ubuntu 24.04 with Alire 2.1.0 (see `.github/workflows/ci.yml`)
- [x] No dependency on meddb, `meddb_common`, or a format C library
- [x] Entry points take arrays + `fs` (plus units / quality); they do not take format-reader types
- [x] The fs gate is unit-tested for refuse / degrade / not-available, including optional notch + jSQI
- [ ] Where a NeuroKit2 function exists, a parity fixture compares Ada vs NeuroKit2 within a documented tolerance
- [ ] First-wave detectors emit marker JSON that meddb can overlay (`plots/README.md`)
- [x] CHARIS-rate (50 Hz) fixtures never invent a dicrotic notch

Phase A covers the NeuroKit2 functions named on the Phase A rows
(`signal_resample`, `signal_interpolate` cubic, `signal_findpeaks`, and
`signal_filter` method `powerline`). The unchecked parity box stays open
because later rows (`ecg_peaks`, `ecg_clean`, `ppg_peaks`, HRV, and the
rest) are not implemented yet. The marker-JSON box stays open because
`r_peak`, `onset`, `systolic`, and `diastolic` are Phase B detectors.
The 50 Hz box is the notch gate: the marker document has an empty
`markers` array and no `kind`. The delineator itself is Phase C. The
fixture is a synthetic CHARIS-rate signal, not a CHARIS recording.

## Phase A status

- [x] fs gate (`Medalg.Common.Sampling_Gate`): refuse below the minimum, degrade until the recommended rate, enable at or above it
- [x] Dicrotic-notch gate: 50 Hz not available, 125 Hz degrade plus low confidence when jSQI allows it, at or above 250 Hz enable when jSQI allows it
- [x] Resample / interpolate, linear and cubic, with an interpolated flag
- [x] Overlapping windows (full frames only)
- [x] Peak helpers (`signal_findpeaks`) and zero-crossings
- [x] Moving-average filter with the Nyquist fs gate (`signal_filter` method `powerline`)
- [ ] Butterworth / sosfilt, the rest of the A–D filter row. Phase A stops at the moving average; adagsl still has no Butter/sosfilt

No hemodynamics or cardio algorithm is in Phase A. SBP, DBP, MAP, HR,
ABP onset, jSQI, dP/dt, PPG beats, and ECG R-peaks are Phase B.

## Alire publishing

- Crate name: `medalg`. License: MIT. Version on this skeleton: `0.1.0-dev`.
- Do not publish `0.1.0-dev` to the community index. First indexed release
  should be a real `0.1.0` after Phase B has tests and the public spec is
  stable.
- Steps when ready: `alr publish`, point the index at
  `https://github.com/RajaSrinivasan/medalg`, and pin that version from
  meddb (path pin is fine until the index entry exists).
- Keep `website` in `alire.toml` on the GitHub URL.

## CI

`.github/workflows/ci.yml` (Ubuntu 24.04): install `gnat` and `gprbuild`,
install Alire 2.1.0, `alr toolchain --select gnat_external` and
`gprbuild=18.0`, then `alr build`. Later jobs: unit tests, and an optional
nightly that pulls a few open PhysioNet arrays for integration. NeuroKit2
parity can be a Python step on fixtures, not a meddb format build.

## Algorithm inventory

Priority follows the phases above (A–E). Effort is S / M / L. "NK parity"
is the NeuroKit2 function to compare, or n/a. "Overlay" is the marker
`kind` (or none). Links in the reference column were checked on 29 Nov
2026 (America/New_York) where a URL is given.

### Common and signal

| Algorithm | Package | Reference | In | Out | Min Hz | Rec Hz | Gate | Validation | NK parity | Overlay | Phase | Effort |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| fs gate | `Medalg.Common` | This plan; PMC12491656 | `fs`, min, recommended | Refuse / Degrade / Not_Available + flag | n/a | n/a | The gate itself | Synthetic rates 50 / 125 / 250 / 500 | n/a | `notes` / quality | A | S |
| Resample / interpolate | `Medalg.Common` | Linear / cubic; flag when used | series, `fs`, target `fs` | series + interpolated flag | source defined | target defined | n/a | Synthetic sinusoids | `signal_resample` | none | A | S |
| Windows | `Medalg.Common` | Overlapping frames | series, length, hop | frames | n/a | n/a | n/a | Synthetic | related `signal_*` helpers | none | A | S |
| Peak / zero-crossing helpers | `Medalg.Common` | Building blocks, not clinical detectors | series, `fs` | candidate indices | depends on caller | depends on caller | inherit caller | Synthetic | `signal_findpeaks` (loose) | none | A | S |
| Filters (moving average, later Butterworth if added) | `Medalg.Common` / `Signal` | NeuroKit `signal_filter`; adagsl has no Butter/sosfilt yet | series, `fs`, band | filtered series | twice cutoff | 4× cutoff | refuse if `fs` too low for the band | Synthetic | `signal_filter` | none | A–D | M |
| Detrend, PSD | `Medalg.Signal` | NeuroKit `signal` | series, `fs` | residual, spectrum | per method | per method | degrade if FFT length short | Synthetic | `signal_detrend`, `signal_psd` | none | D | M |

### ECG, PPG, and other NeuroKit-like modalities

| Algorithm | Package | Reference | In | Out | Min Hz | Rec Hz | Gate | Validation | NK parity | Overlay | Phase | Effort |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ECG clean | `Medalg.ECG` | NeuroKit `ecg_clean` | ECG, `fs` | cleaned ECG | 128 | 250–500 | refuse &lt;100; degrade 100–127 | mitdb / Fantasia | `ecg_clean` | none | B | S |
| ECG R-peaks | `Medalg.ECG` | NeuroKit `ecg_peaks` (Elgendi / Hamilton-style) | ECG, `fs` | R indices, HR | 128 | 250–500 | refuse &lt;100; interpolate peak time 100–127 | mitdb, Fantasia, AFDB | `ecg_peaks` | `r_peak` | B | M |
| ECG rate | `Medalg.ECG` | From RR | R indices, `fs` | HR series | inherits peaks | inherits peaks | inherit | same | `ecg_rate` | series `HR` | B | S |
| ECG quality | `Medalg.ECG` | NeuroKit `ecg_quality` | ECG, peaks, `fs` | per-beat quality | 128 | 250 | inherit | mitdb | `ecg_quality` | notes | D | S |
| ECG delineation | `Medalg.ECG` | NeuroKit `ecg_delineate` | ECG, R-peaks, `fs` | P/QRS/T onsets and ends | 250 | 500 | degrade 125–249; refuse &lt;125 | QTDB, LUDB if used | `ecg_delineate` | `qrs`, `t_end` | C | L |
| PPG clean | `Medalg.PPG` | NeuroKit `ppg_clean` | PPG, `fs` | cleaned PPG | 25 | 125 | refuse &lt;25 | MIMIC PLETH arrays, PTT-PPG | `ppg_clean` | none | B | S |
| PPG beats / HR | `Medalg.PPG` | Elgendi 2013; [ppg-beats](https://github.com/peterhcharlton/ppg-beats); Charlton Physiol Meas 2022 | PPG, `fs` | peaks, onsets, HR | 25 | 125 | refuse &lt;25; degrade 25–49 | PTT-PPG 500 Hz, MIMIC 125 Hz | `ppg_peaks` | `onset` / peak on PPG | B | M |
| PPG morphological fiducials | `Medalg.PPG` | [pyPPG](https://github.com/godamartonaron/GODA_pyPPG); Goda 2024 PMC11003363 | PPG, `fs` | notch-like fiducials | 100 | 250–500 | NA &lt;100 | PTT-PPG, VitalDB | n/a (beyond NK) | optional | E | L |
| RSP clean, peaks, rate | `Medalg.RSP` | NeuroKit `rsp_*` | RSP, `fs` | cycles, rate | 25 | 50–100 | refuse &lt;10 | Fantasia respiration, Sleep-EDF | `rsp_clean`, `rsp_peaks`, `rsp_rate` | breath marks | D | M |
| EDA phasic/tonic, SCR | `Medalg.EDA` | NeuroKit `eda_*` | EDA, `fs` | tonic, phasic, SCR | 2 (tonic) | 16+ (phasic) | refuse &lt;2 | NeuroKit examples / EDF | `eda_phasic`, `eda_peaks` | SCR | D | M |
| EMG amplitude, onset | `Medalg.EMG` | NeuroKit `emg_*` | EMG, `fs` | envelope, onsets | 200 | 1000 | refuse &lt;200; degrade 200–499 | when a fixture is available | `emg_amplitude`, `emg_activation` | onset | E | M |
| EOG blinks | `Medalg.EOG` | NeuroKit `eog_*` | EOG, `fs` | blink times | 50 | 100–250 | refuse &lt;50 | NeuroKit `eog_100hz` via meddb CSV later | `eog_peaks` | blink | E | M |
| EEG band power | `Medalg.EEG` | Basic filters, not MNE | EEG, `fs` | band powers | 64 | 250–500 | refuse if `fs` &lt; 2× band | FIF/EEGLAB once meddb reads them | limited `eeg_*` / n/a | none | E | M |
| HRV time domain | `Medalg.HRV` | Task Force 1996; NeuroKit `hrv_time` | NN or RR | SDNN, RMSSD, … | 128 (ECG used) | 250–500 | degrade 128–249; refuse ECG &lt;100 | Fantasia, NSRDB | `hrv_time` | none | D | M |
| HRV frequency domain | `Medalg.HRV` | Task Force 1996 (NN often interpolated to 4 Hz) | NN | LF, HF, … | 128 (ECG) | 250–500 | interpolate NN and flag; refuse ECG &lt;100 | Fantasia | `hrv_frequency` | none | D | M |
| HRV nonlinear | `Medalg.HRV` | NeuroKit `hrv_nonlinear` | NN | Poincaré, … | inherits | inherits | inherit | Fantasia | `hrv_nonlinear` | none | D | M |
| Sample entropy and related | `Medalg.Complexity` | NeuroKit `complexity` | series | entropy values | inherit source | inherit source | inherit | Synthetic / RR | `entropy_sample` and aliases | none | E | M |
| Epochs | `Medalg.Epochs` | NeuroKit `epochs` | series, events, window | epoch table | inherit | inherit | inherit | evented fixtures | `epochs_create` | bands | E | S |
| Events | `Medalg.Events` | NeuroKit `events` | event lists | normalized events | n/a | n/a | n/a | n/a | `events_*` | bands | E | S |

### Hemodynamics

| Algorithm | Package | Reference | In | Out | Min Hz | Rec Hz | Gate | Validation | NK parity | Overlay | Phase | Effort |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ABP onset (wabp) | `Medalg.Hemodynamics.ABP` | [Zong et al. 2003](https://www.cinc.org/Proceedings/2003/pdf/259.pdf); [wabp.c](https://physionet.org/files/wfdb/10.7.0/app/wabp.c); [wabp.m](https://physionet.org/files/cardiac-output/1.0.0/code/2analyze/wabp.m) | ABP, mmHg, `fs` | onset index | 100 (scale 128 ms window) | 125 | refuse &lt;80; degrade 80–124 | slpdb (99.31% of 368,364; onset ≤20 ms on 96.41% of 39,848). CHARIS 50 Hz: refuse or clearly experimental | n/a | `onset` on ABP | B | M |
| SBP, DBP, MAP, PP, HR | `Medalg.Hemodynamics.ABP` | PhysioNet `abpfeature.m` | ABP + onsets, `fs` | per-beat pressures, HR | 60 | 125 | refuse &lt;50; degrade 50–99 | MIMIC 125 Hz (when credentials exist); Fantasia 250 Hz CNBP | n/a | `systolic`, `diastolic` | B | S |
| dP/dt max | `Medalg.Hemodynamics.ABP` | Upstroke max derivative | ABP + onsets, `fs` | mmHg/s + flag | 100 | 250–500 | NA &lt;100; degrade 100–249 (incl. MIMIC 125) | VitalDB 500 Hz tracks; MIMIC as degrade case | n/a | optional | B | S |
| Dicrotic notch (optional) | `Medalg.Hemodynamics.ABP` | [Li et al. 2009](https://doi.org/10.1016/j.bspc.2009.06.002) delineator | ABP + onsets + jSQI, `fs` | optional notch time | 100 | 250–500 | **NA &lt;100 Hz (CHARIS always NA). Optional degrade 100–249 only if jSQI is good; callers may skip. Recommended ≥250.** | Fantasia 250 Hz; VitalDB 500 Hz; CHARIS 50 Hz must be NA | n/a | `dicrotic` only when returned | C | M |
| LVET / STI | `Medalg.Hemodynamics.ABP` | LVET = onset to notch; PEP needs ECG | ECG + ABP, `fs` | PEP, LVET | 100 (LVET needs notch) | 250–500 | LVET follows notch policy | same as notch | n/a | none or interval | C | M |
| Augmentation index | `Medalg.Hemodynamics.ABP` | (P2−P1)/PP after inflection | ABP, `fs` | AIx + flag | 250 | 500 | **NA &lt;250 Hz** (do not report on MIMIC 125) | VitalDB / high-rate ABP | n/a | optional | E | M |
| Aboy 2005 systolic peak | `Medalg.Hemodynamics.ABP` | [Aboy et al. 2005](https://www.mateoaboy.com/f5/page16/files/Aboy.05.pdf) (Se 99.36%, +P 98.43%, n=42,539) | ABP / ICP / SpO2, `fs` | systolic or percussion peak | 100 | 125 | refuse &lt;100 | PICU-like sets if available; Aboy used 125 Hz | n/a | systolic | E | L |
| jSQI / SAI | `Medalg.Hemodynamics.SQI` | [Sun et al. 2006](https://cinc.org/archives/2006/pdf/0013.pdf); [jSQI.m](https://physionet.org/files/cardiac-output/1.0.0/code/2analyze/jSQI.m) | features + onsets + ABP, `fs` | binary beat flags, good fraction | 100 | 125 | scale 0.5 s thresholds; refuse &lt;50 | MIMIC II | n/a | notes / drop bad beats | B | S |
| PPG SQI (skewness) | `Medalg.Hemodynamics.SQI` | Elgendi; BP-Benchmark practice | PPG beats, `fs` | quality | 25 | 125 | same as PPG beats | PulseDB / BP-Benchmark fixtures if used | related `ppg_quality` | notes | D | S |
| wSQI | `Medalg.Hemodynamics.SQI` | Li / Clifford fuzzy ABP SQI | ABP ± ECG, `fs` | 0–1 quality | 100 | 125 | refuse &lt;100 | MIMIC | n/a | notes | E | M |
| Liljestrand–Zander CO | `Medalg.Hemodynamics.Cardiac_Output` | [Sun et al. 2009](https://pmc.ncbi.nlm.nih.gov/articles/PMC3107992/); [est05_Lilj.m](https://physionet.org/files/cardiac-output/1.0.0/code/3estimate/est05_Lilj.m): `CO ~ (PP/(SBP+DBP))*HR` | PP, SBP, DBP, HR | uncalibrated CO | 60 | 125 | inherits beat-feature gate | MIMIC II n=120 vs thermodilution (best of 11); 125 Hz | n/a | series | C | S |
| MAP, Herd, LidCO RMS | `Medalg.Hemodynamics.Cardiac_Output` | est01, est06, est09 in [cardiac-output 1.0.0](https://physionet.org/content/cardiac-output/1.0.0/) | beat features | uncalibrated CO | 60 | 125 | inherit | same toolbox | n/a | series | D | S |
| Windkessel / systolic area / RC decay | `Medalg.Hemodynamics.Cardiac_Output` | est02, est03, est04, est07, est10 | ABP contour, `fs` | uncalibrated CO | 100 | 125 | degrade 100–124; SA variants that need ejection time follow the notch policy | same toolbox | n/a | series | D | M |
| Wesseling Modelflow | `Medalg.Hemodynamics.Cardiac_Output` | est11_mf | ABP, age, sex, `fs` | uncalibrated CO / SV | 100 | 125–200 | degrade | same toolbox | n/a | series | E | L |
| Pulsion-style | `Medalg.Hemodynamics.Cardiac_Output` | est08 | ABP contour | uncalibrated CO | 100 | 125 | degrade | optional / later | n/a | series | E | L |
| PAT / PTT / PWV | `Medalg.Hemodynamics.PTT_PWV` | Mukkamala reviews; [PTT-PPG 1.1.0](https://physionet.org/content/pulse-transit-time-ppg/1.1.0/) | ECG + PPG or ABP, path length, `fs` | PAT, PTT, PWV | 125 | 500–1000 | NA &lt;100; degrade 100–499 with interpolation (incl. MIMIC 125). Do not trust MIMIC inter-waveform delays. PWV needs a path length | PTT-PPG 500 Hz | n/a | none or two-site marks | C | M |
| Sequence BRS, xBRS, BPV | `Medalg.Hemodynamics.BRS` | Bertinieri / Parati; [Westerhof xBRS](https://pmc.ncbi.nlm.nih.gov/articles/PMC5704083/); [Barokit](https://github.com/drmanish007/Barokit) | SBP + RR | ms/mmHg, BPV | 50 (beat series) | 125 | flag timing confidence below 125 Hz | CHARIS (flagged), Fantasia | n/a | none | D | M |
| PPG cuffless-BP features | `Medalg.Hemodynamics.PPG_BP` | [PulseDB](https://github.com/pulselabteam/PulseDB); [BP-Benchmark](https://github.com/inventec-ai-center/bp-benchmark) | PPG (± ECG), `fs` | feature table, not a BP model | 100 | 250–500 | notch-like features NA &lt;100; PAT follows PTT gate | PulseDB 125/500 split | n/a | none | E | M |

### Cardio (QT, ST, arrhythmia)

| Algorithm | Package | Reference | In | Out | Min Hz | Rec Hz | Gate | Validation | NK parity | Overlay | Phase | Effort |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| QTc (Bazett, Fridericia, Framingham, Hodges) | `Medalg.Cardio.QT` | Standard formulas on already measured QT and RR | QT, RR | four QTc values | 250 (for measuring QT) | 500 | degrade QT timing 125–249; refuse &lt;125 (CHARIS ECG not for QTc) | [QTDB](https://physionet.org/content/qtdb/1.0.0/) 250 Hz | weak / n/a in NK | none | C | S |
| ST amplitude / slope | `Medalg.Cardio.ST` | AHA / CSE J+60/80 ms | ECG + delineation, `fs` | ST level, slope | 250 | 500 | degrade 125–249; NA &lt;125 | [edb](https://physionet.org/content/edb/1.0.0/) 250 Hz; [stdb](https://physionet.org/content/stdb/1.0.0/) 360 Hz | weak in NK | `j_point` | D | M |
| AF / RR irregularity | `Medalg.Cardio.Arrhythmia` | Tateno–Glass; Lake–Moorman COSEn; [Challenge 2017](https://physionet.org/content/challenge-2017/1.0.0/) | RR or ECG | AF flag, scores | 128 (if from ECG) | 250 | refuse ECG &lt;100 if peaks come from ECG | [AFDB](https://physionet.org/content/afdb/1.0.0/), [NSRDB](https://physionet.org/content/nsrdb/1.0.0/), Challenge 2017 | n/a (NK is weak here) | bands `af` | C | M |
| Ectopic RR correction | `Medalg.Cardio.Arrhythmia` | HRV Task Force; Lipponen | RR | corrected NN | 128 | 250 | same as HRV | NSRDB / Fantasia | related `hrv` helpers | none | C | S |

## Marker JSON (MeddbPlots)

See `plots/README.md`. First-wave kinds: `r_peak`, `onset`, `systolic`,
`diastolic`. Later: `dicrotic` (only when the algorithm returned a notch),
`qrs`, `t_end`, `j_point`, HRV beat times, and `af` bands. Markers omitted
by the fs or jSQI gate stay out of `markers` and may appear in `notes`.
meddb implements `plot_recording(..., overlays=)` and `--markers FILE`.

## Relationship to meddb

meddb remains the format toolkit and the source of integration recordings
(slpdb, Fantasia, CHARIS, PTT-PPG, and credentialed MIMIC when available).
A later meddb PR should pin this crate (path or Alire), document the
overlay hook under `julia/`, and not vendor a second copy of the algorithms
under `crates/meddb_algorithms`.
