# Hemodynamics.BRS

**Package:** `Medalg.Hemodynamics.BRS`

- Sequence method (Bertinieri / Parati): runs of three or more beats with
  concordant SBP and RR changes; slope of RR versus SBP.
- xBRS (Westerhof): 10 s windows, 1 s steps, resample to 1 Hz, lag 0–5 s,
  `SD(RR)/SD(SBP)` at the best significant lag
  ([PMC5704083](https://pmc.ncbi.nlm.nih.gov/articles/PMC5704083/)).
- Blood-pressure variability (SD, RMSSD, LF/HF of SBP).

Open code: [Barokit](https://github.com/drmanish007/Barokit).

These methods use a **beat series**. They can run when SBP and RR exist,
including at 50 Hz, but onset and R-peak timing error inflates the slope
uncertainty — set a confidence flag below 125 Hz. Recommended 125–250 Hz
for the source waveforms. Priority P2.
