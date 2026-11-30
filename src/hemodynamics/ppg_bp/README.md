# Hemodynamics.PPG_BP

**Package:** `Medalg.Hemodynamics.PPG_BP`

Morphological and timing features used in cuffless BP research (pulse
widths, areas, slopes, PAT when ECG is present). This package ships
**features**, not a trained SBP/DBP model.

References: [PulseDB](https://github.com/pulselabteam/PulseDB)
([Wang et al. 2022](https://www.frontiersin.org/journals/digital-health/articles/10.3389/fdgth.2022.1090854/full));
[BP-Benchmark](https://github.com/inventec-ai-center/bp-benchmark)
([PMC10030661](https://pmc.ncbi.nlm.nih.gov/articles/PMC10030661/));
[pyPPG](https://github.com/godamartonaron/GODA_pyPPG).

## Sampling rates

Beats: min 25 Hz, recommended 125 Hz. Notch-like or high-order
morphology: min 100 Hz, recommended 250–500 Hz; not available below
100 Hz. PAT features follow the PTT_PWV gate. Priority P2.
