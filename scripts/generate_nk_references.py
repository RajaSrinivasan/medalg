#!/usr/bin/env python3
"""Write the NeuroKit2 fixtures committed under tests/.

Phase A compares Ada output with NeuroKit2 0.2.12 (see
scripts/requirements-nk.txt). Re-run this script to refresh the files,
then commit the result together with the script.

    python3 scripts/generate_nk_references.py
    python3 scripts/generate_nk_references.py --check
    python3 scripts/generate_nk_references.py --fetch-mitdb

--check rebuilds every derived file in a temporary directory. Input
fixtures, peak tables, and linear/filter references are compared byte for
byte. A series whose header states tolerance_abs is compared numerically
at that tolerance. Cubic interpolation is the reason: the same SciPy
wheel calls OpenBLAS, and that library is built DYNAMIC_ARCH, so a
different CPU kernel changes the last bits. Those deltas are far inside
the 1e-6 cubic tolerance and must not fail CI. The Ada tests still read
the committed files and stay at the tolerances below.

--check reads the committed MIT-BIH excerpt and does not download
anything. --fetch-mitdb re-decodes record 100 from PhysioNet (format 212,
MLII, first 10 s, (adc - 1024) / 200 mV).

Absolute tolerances enforced by tests/src/medalg_tests.adb:

* linear resample vs signal_resample(..., method="numpy"): 1e-8
* cubic resample vs signal_interpolate(..., method="cubic"), or
  scipy.interpolate.CubicSpline(bc_type="not-a-knot") below 4 samples: 1e-6
* moving average vs signal_filter(..., method="powerline"): 1e-8
* peak index, onset, and right trough: exact
* prominence and half-prominence width vs signal_findpeaks: 1e-6
* neighbouring-peak distance: 1e-9

signal_findpeaks parity is the building-block comparison from PLAN.md.
It is not an ECG R-peak detector (that is Phase B, ecg_peaks).
"""

from __future__ import annotations

import argparse
import filecmp
import re
import sys
import tempfile
import urllib.request
from pathlib import Path

import neurokit2 as nk
import numpy as np
from scipy.interpolate import CubicSpline

ABS_TOL = re.compile(r"tolerance_abs=(?P<tol>[0-9.eE+-]+)")

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "tests" / "fixtures"
REFERENCE = ROOT / "tests" / "reference"
NK_VERSION = nk.__version__
MITDB_SAMPLES = 3600
MITDB_FS = 360.0


def fmt(value: float) -> str:
    return format(float(value), ".16E")


def write_lines(path: Path, lines: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(f"{line}\n" for line in lines), encoding="utf-8")


def write_series(path: Path, values: np.ndarray, header: list[str]) -> None:
    lines = [f"# {line}" for line in header]
    lines.extend(fmt(v) for v in np.asarray(values, dtype=float))
    write_lines(path, lines)


def read_series(path: Path) -> np.ndarray:
    values = []
    for line in path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        if "," in stripped:
            continue
        values.append(float(stripped))
    return np.asarray(values, dtype=float)


def decode_212_mlii(blob: bytes, count: int) -> np.ndarray:
    """First channel of a WFDB format-212 record, in ADC units."""
    samples = np.empty(count, dtype=np.float64)
    for i in range(count):
        b0 = blob[3 * i]
        b2 = blob[3 * i + 2]
        value = ((b2 & 0x0F) << 8) | b0
        if value & 0x800:
            value -= 0x1000
        samples[i] = value
    return samples


def fetch_mitdb() -> np.ndarray:
    header_url = "https://physionet.org/files/mitdb/1.0.0/100.hea"
    data_url = "https://physionet.org/files/mitdb/1.0.0/100.dat"
    header = urllib.request.urlopen(header_url, timeout=60).read().decode("ascii")
    first = header.splitlines()[1].split()
    # 100.dat 212 200 11 1024 995 ...
    gain = float(first[2])
    baseline = float(first[4])
    blob = urllib.request.urlopen(data_url, timeout=120).read()
    adc = decode_212_mlii(blob, MITDB_SAMPLES)
    if int(adc[0]) != int(float(first[5])):
        raise SystemExit(
            f"format-212 decode mismatch: first ADC {adc[0]} != header {first[5]}"
        )
    return (adc - baseline) / gain


def sinusoid() -> np.ndarray:
    fs = 250.0
    count = 500
    t = np.arange(count) / fs
    return np.sin(2.0 * np.pi * 3.0 * t) + 0.25 * np.sin(2.0 * np.pi * 7.0 * t)


def filter_signal() -> np.ndarray:
    rng = np.random.default_rng(1)
    fs = 250.0
    count = 1000
    t = np.arange(count) / fs
    return (
        np.sin(2.0 * np.pi * 5.0 * t)
        + 0.2 * np.sin(2.0 * np.pi * 50.0 * t)
        + 0.05 * rng.normal(size=count)
    )


def peak_signal() -> np.ndarray:
    return np.array(
        [0, 1, 2, 3, 2, 1, 0, 1, 3, 1, 0, 2, 2, 2, 0, 0, 5, 0],
        dtype=float,
    )


def cubic_reference(values: np.ndarray, desired: int) -> np.ndarray:
    """Match signal_interpolate cubic, with CubicSpline below 4 samples."""
    count = len(values)
    xp = np.linspace(0.0, 1.0, count, endpoint=False)
    xq = np.linspace(0.0, 1.0, desired, endpoint=False)
    if count >= 4:
        return np.asarray(
            nk.signal_interpolate(xp, values, x_new=xq, method="cubic"),
            dtype=float,
        )
    spline = CubicSpline(xp, values, bc_type="not-a-knot")
    out = np.asarray(spline(xq), dtype=float)
    out = np.where(xq < xp[0], values[0], out)
    out = np.where(xq > xp[-1], values[-1], out)
    return out


def linear_reference(values: np.ndarray, fs: float, target: float) -> np.ndarray:
    return np.asarray(
        nk.signal_resample(
            values,
            sampling_rate=fs,
            desired_sampling_rate=target,
            method="numpy",
        ),
        dtype=float,
    )


def write_peaks(path: Path, info: dict, header: list[str]) -> None:
    peaks = np.asarray(info["Peaks"], dtype=int)
    height = np.asarray(info["Height"], dtype=float)
    width = np.asarray(info["Width"], dtype=float)
    distance = np.asarray(info["Distance"], dtype=float)
    onset = np.asarray(info["Onsets"], dtype=float)
    offset = np.asarray(info["Offsets"], dtype=float)
    lines = [f"# {line}" for line in header]
    lines.append("index,prominence,width,has_distance,distance,onset,right_trough")
    for i in range(len(peaks)):
        has_distance = 0 if np.isnan(distance[i]) else 1
        distance_text = "0.0000000000000000E+00" if has_distance == 0 else fmt(distance[i])
        onset_i = -1 if np.isnan(onset[i]) else int(onset[i])
        offset_i = -1 if np.isnan(offset[i]) else int(offset[i])
        lines.append(
            f"{int(peaks[i])},{fmt(height[i])},{fmt(width[i])},"
            f"{has_distance},{distance_text},{onset_i},{offset_i}"
        )
    write_lines(path, lines)


def build(root: Path, mitdb: np.ndarray) -> None:
    fixtures = root / "tests" / "fixtures"
    reference = root / "tests" / "reference"
    sine = sinusoid()
    noisy = filter_signal()
    peaks_in = peak_signal()
    short = np.array([0.0, 1.0, 0.25], dtype=float)

    write_series(
        fixtures / "sinusoid.csv",
        sine,
        [
            "signature=sinusoid-250hz-2s",
            "fs=250 duration_s=2 formula=sin(2*pi*3*t)+0.25*sin(2*pi*7*t)",
        ],
    )
    write_series(
        fixtures / "filter_signal.csv",
        noisy,
        [
            "signature=filter-signal-seed-1",
            "fs_of_synthesis=250 n=1000",
            "sin(2*pi*5*t)+0.2*sin(2*pi*50*t)+0.05*normal(seed=1)",
        ],
    )
    write_series(
        fixtures / "peak_signal.csv",
        peaks_in,
        ["signature=peak-signal-triangles", "synthetic local maxima, not an ECG"],
    )
    write_series(
        fixtures / "cubic_n3.csv",
        short,
        [
            "signature=cubic-n3",
            "three samples; NeuroKit interp1d cubic rejects this length",
        ],
    )
    write_series(
        fixtures / "mitdb100_mlii_10s.csv",
        mitdb,
        [
            "signature=mitdb-100-mlii-10s",
            "MIT-BIH Arrhythmia Database record 100, MLII, first 10 s",
            "PhysioNet mitdb/1.0.0 https://physionet.org/content/mitdb/1.0.0/",
            "format 212, fs=360, physical_mV=(adc-1024)/200",
            "samples=3600",
            "Used as a public sample array for signal_findpeaks and signal_resample.",
            "This is not an ecg_peaks / R-peak reference (Phase B).",
        ],
    )

    write_series(
        reference / "resample_linear_sinusoid.csv",
        linear_reference(sine, 250.0, 80.0),
        [
            "signature=resample-linear-sinusoid-250-to-80",
            f"neurokit2={NK_VERSION}",
            "call=signal_resample method=numpy sampling_rate=250 desired_sampling_rate=80",
            "input=tests/fixtures/sinusoid.csv",
            "tolerance_abs=1e-8",
        ],
    )
    write_series(
        reference / "resample_cubic_sinusoid.csv",
        cubic_reference(sine, int(round(len(sine) * 80.0 / 250.0))),
        [
            "signature=resample-cubic-sinusoid-250-to-80",
            f"neurokit2={NK_VERSION}",
            "call=signal_interpolate method=cubic on the signal_resample numpy grid",
            "input=tests/fixtures/sinusoid.csv",
            "tolerance_abs=1e-6",
        ],
    )
    desired_mitdb = int(round(len(mitdb) * 125.0 / MITDB_FS))
    write_series(
        reference / "resample_linear_mitdb.csv",
        linear_reference(mitdb, MITDB_FS, 125.0),
        [
            "signature=resample-linear-mitdb-360-to-125",
            f"neurokit2={NK_VERSION}",
            "call=signal_resample method=numpy sampling_rate=360 desired_sampling_rate=125",
            "input=tests/fixtures/mitdb100_mlii_10s.csv",
            "tolerance_abs=1e-8",
        ],
    )
    write_series(
        reference / "resample_cubic_mitdb.csv",
        cubic_reference(mitdb, desired_mitdb),
        [
            "signature=resample-cubic-mitdb-360-to-125",
            f"neurokit2={NK_VERSION}",
            "call=signal_interpolate method=cubic on the signal_resample numpy grid",
            "input=tests/fixtures/mitdb100_mlii_10s.csv",
            "tolerance_abs=1e-6",
        ],
    )
    write_series(
        reference / "resample_cubic_n3.csv",
        cubic_reference(short, 8),
        [
            "signature=resample-cubic-n3-to-8",
            f"neurokit2={NK_VERSION} scipy_cubic_spline_not_a_knot",
            "input=tests/fixtures/cubic_n3.csv desired_length=8",
            "tolerance_abs=1e-6",
            "NeuroKit signal_interpolate method=cubic needs at least 4 samples.",
        ],
    )
    write_series(
        reference / "filter_powerline_250.csv",
        nk.signal_filter(noisy, sampling_rate=250, method="powerline", powerline=50),
        [
            "signature=filter-powerline-fs250-line50",
            f"neurokit2={NK_VERSION}",
            "call=signal_filter method=powerline sampling_rate=250 powerline=50",
            "input=tests/fixtures/filter_signal.csv",
            "window=int(250/50)=5 matches Band_Filter high_hz=50 at fs=250",
            "tolerance_abs=1e-8",
        ],
    )
    write_series(
        reference / "filter_powerline_150.csv",
        nk.signal_filter(noisy, sampling_rate=150, method="powerline", powerline=50),
        [
            "signature=filter-powerline-fs150-line50",
            f"neurokit2={NK_VERSION}",
            "call=signal_filter method=powerline sampling_rate=150 powerline=50",
            "input=tests/fixtures/filter_signal.csv",
            "window=int(150/50)=3; fs=150 is below the recommended 4*50 Hz",
            "tolerance_abs=1e-8",
        ],
    )

    raw_peaks = nk.signal_findpeaks(peaks_in)
    write_peaks(
        reference / "peaks_synthetic.csv",
        raw_peaks,
        [
            "signature=peaks-synthetic-unfiltered",
            f"neurokit2={NK_VERSION}",
            "call=signal_findpeaks",
            "input=tests/fixtures/peak_signal.csv",
            "tolerance_prominence=1e-6 tolerance_width=1e-6 tolerance_distance=1e-9",
        ],
    )
    write_peaks(
        reference / "peaks_absolute.csv",
        nk.signal_findpeaks(peaks_in, height_min=2.5),
        [
            "signature=peaks-absolute-min-2.5",
            f"neurokit2={NK_VERSION}",
            "call=signal_findpeaks height_min=2.5",
            "input=tests/fixtures/peak_signal.csv",
            "limits=min_prominence=2.5",
            "tolerance_prominence=1e-6 tolerance_width=1e-6 tolerance_distance=1e-9",
        ],
    )
    write_peaks(
        reference / "peaks_relative.csv",
        nk.signal_findpeaks(peaks_in, relative_height_min=0.0),
        [
            "signature=peaks-relative-min-0",
            f"neurokit2={NK_VERSION}",
            "call=signal_findpeaks relative_height_min=0 relative_mean=True",
            "input=tests/fixtures/peak_signal.csv",
            "limits=rel_min=0 z-score ddof=1 of prominences",
            "tolerance_prominence=1e-6 tolerance_width=1e-6 tolerance_distance=1e-9",
        ],
    )
    write_peaks(
        reference / "peaks_mitdb100.csv",
        nk.signal_findpeaks(mitdb),
        [
            "signature=peaks-mitdb100-mlii-10s",
            f"neurokit2={NK_VERSION}",
            "call=signal_findpeaks",
            "input=tests/fixtures/mitdb100_mlii_10s.csv",
            "fs=360 record=mitdb/100 channel=MLII seconds=10",
            "tolerance_prominence=1e-6 tolerance_width=1e-6 tolerance_distance=1e-9",
            "Loose PLAN.md parity: signal_findpeaks, not ecg_peaks.",
        ],
    )


def header_and_values(path: Path) -> tuple[list[str], list[str]]:
    header: list[str] = []
    values: list[str] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("#"):
            header.append(line)
        elif line.strip():
            values.append(line.strip())
    return header, values


def series_tolerance(header: list[str]) -> float | None:
    match = ABS_TOL.search("\n".join(header))
    if match is None:
        return None
    return float(match.group("tol"))


def compare_series(rel: Path, expected: Path, actual: Path, tol: float) -> str | None:
    exp_header, exp_values = header_and_values(expected)
    act_header, act_values = header_and_values(actual)
    if exp_header != act_header:
        return f"header differs {rel}"
    if len(exp_values) != len(act_values):
        return (
            f"length differs {rel}: regenerated {len(act_values)}, "
            f"committed {len(exp_values)}"
        )
    max_abs = 0.0
    for got, want in zip(act_values, exp_values):
        max_abs = max(max_abs, abs(float(got) - float(want)))
    if max_abs > tol:
        return (
            f"exceeds tolerance {rel}: max_abs={max_abs:.6e} "
            f"tolerance_abs={tol:.0e}"
        )
    print(f"  {rel} max_abs={max_abs:.6e} tolerance_abs={tol:.0e}")
    return None


def diff_tree(expected: Path, actual: Path) -> list[str]:
    mismatches = []
    for path in sorted(expected.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(expected)
        other = actual / rel
        if not other.is_file():
            mismatches.append(f"missing {rel}")
            continue
        tol = series_tolerance(header_and_values(path)[0])
        if tol is None:
            if not filecmp.cmp(path, other, shallow=False):
                mismatches.append(f"differs {rel}")
            continue
        mismatch = compare_series(rel, path, other, tol)
        if mismatch is not None:
            mismatches.append(mismatch)
    for path in sorted(actual.rglob("*")):
        if path.is_file() and not (expected / path.relative_to(actual)).is_file():
            mismatches.append(f"unexpected {path.relative_to(actual)}")
    return mismatches


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help=(
            "regenerate into a temp directory; byte-compare files with no "
            "tolerance_abs, and compare the others at that absolute tolerance"
        ),
    )
    parser.add_argument(
        "--fetch-mitdb",
        action="store_true",
        help="re-download MIT-BIH record 100 instead of using the committed excerpt",
    )
    args = parser.parse_args()
    if NK_VERSION != "0.2.12":
        print(f"expected neurokit2 0.2.12, found {NK_VERSION}", file=sys.stderr)
        return 1
    import pandas
    import scipy

    print(
        "reference toolchain "
        f"neurokit2={NK_VERSION} numpy={np.__version__} "
        f"scipy={scipy.__version__} pandas={pandas.__version__}"
    )

    committed = FIXTURES / "mitdb100_mlii_10s.csv"
    if args.fetch_mitdb or not committed.is_file():
        mitdb = fetch_mitdb()
    else:
        mitdb = read_series(committed)

    if args.check:
        with tempfile.TemporaryDirectory() as tmp:
            build(Path(tmp), mitdb)
            mismatches = []
            mismatches.extend(diff_tree(FIXTURES, Path(tmp) / "tests" / "fixtures"))
            mismatches.extend(diff_tree(REFERENCE, Path(tmp) / "tests" / "reference"))
        if mismatches:
            print("NeuroKit2 references are stale:", file=sys.stderr)
            for item in mismatches:
                print(f"  {item}", file=sys.stderr)
            return 1
        print(f"references match neurokit2 {NK_VERSION}")
        return 0

    build(ROOT, mitdb)
    print(f"wrote fixtures and references with neurokit2 {NK_VERSION}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
