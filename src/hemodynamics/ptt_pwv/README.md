# Hemodynamics.PTT_PWV

**Package:** `Medalg.Hemodynamics.PTT_PWV`

Pulse arrival time (ECG R to peripheral pulse), pulse transit time
(proximal to distal pulse), and pulse wave velocity (needs a path length).

Preferred open set: [Pulse Transit Time PPG v1.1.0](https://physionet.org/content/pulse-transit-time-ppg/1.1.0/)
(stored ECG and PPG at **500 Hz**). MIMIC inter-waveform delays are not
always trustworthy for PTT (PhysioNet warns about this).

## Sampling rates

PTT changes of about 5–15 ms can correspond to a 10 mmHg BP change, so
timing resolution of 1–2 ms is the research target (500–1000 Hz), with
parabolic interpolation as a degrade path at lower rates.

| fs | Action |
| --- | --- |
| &lt;100 Hz | Not available (CHARIS 50 Hz) |
| 100–499 Hz, including MIMIC 125 Hz | Degrade: interpolate fiducials, set a confidence flag |
| 500–1000 Hz | Recommended (PTT-PPG, many VitalDB tracks) |

Priority P1. Do not report PWV without a documented path length.
