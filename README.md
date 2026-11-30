# medalg

Ada library of physiologic signal algorithms: NeuroKit-like ECG, PPG, and HRV,
plus a hemodynamic and cardio set that NeuroKit2 does not cover well.

The public API is sample arrays plus a sampling rate (and units or quality
flags). This crate does not depend on [meddb](https://github.com/RajaSrinivasan/meddb)
or on any waveform file-format binding. meddb is a consumer: it reads
recordings, calls medalg, and can overlay detections in `MeddbPlots`.

License: MIT, the same license meddb declares.

This `main` branch is the project stub. The package skeleton, Alire manifest,
and the algorithm plan live on the `plan` branch until they are merged.
