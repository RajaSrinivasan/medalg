# Hemodynamics.Cardiac_Output

**Package:** `Medalg.Hemodynamics.Cardiac_Output`

Pulse-contour estimators as compared by Sun et al. 2009
([PMC3107992](https://pmc.ncbi.nlm.nih.gov/articles/PMC3107992/)) and
shipped in the PhysioNet toolbox
[cardiac-output 1.0.0](https://physionet.org/content/cardiac-output/1.0.0/)
(`code/3estimate/`, including `estimateCO.m` and `est01`–`est11`).
Liljestrand–Zander (`est05_Lilj.m`: `CO ~ (PP/(SBP+DBP))*HR`) was
significantly better than MAP on MIMIC II (n=120) versus thermodilution.

These methods consume **beat features**, which Sun extracted from **125 Hz**
MIMIC ABP. They inherit the SBP/DBP/HR gate: min about 60 Hz, recommended
125 Hz. They do not themselves require a dicrotic notch, except systolic-area
variants that use ejection duration — those follow the notch policy.

| ID | Method | Priority |
| --- | --- | --- |
| est01 | MAP | P1 |
| est05 | Liljestrand–Zander | P1 |
| est06 | Herd (MAP−DBP) | P1 |
| est09 | LidCO-style RMS | P1 |
| est02, est10 | Windkessel / RC decay | P2 |
| est03, est04, est07 | Systolic area family | P2 (ejection duration optional) |
| est11 | Wesseling Modelflow | P2, larger effort |
| est08 | Pulsion-style | P3 (commercial-inspired) |

Toolbox evaluation data on PhysioNet may require a credentialed account;
the MATLAB sources fetched on 29 Nov 2026.
