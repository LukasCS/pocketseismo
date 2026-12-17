"""Re-measures every number in the README.

  1. On the real RJOB recording, computed fresh with ObsPy and SciPy: the Swift band-pass against
     scipy.signal.butter + sosfilt, the Swift STA/LTA against obspy classic_sta_lta, and the Swift trigger times
     against obspy trigger_onset, on all three axes.
  2. 500 simulated quakes: how many trigger, and the errors in magnitude, distance and arrival times.

Usage: python tools/prove.py
Needs: Swift 6 (or SWIFT_PREFIX); pip install obspy==1.4.2 "setuptools<81"
"""
import json
import pathlib
import sys
import warnings

warnings.filterwarnings("ignore")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from swift_tool import recorder  # noqa: E402

import numpy as np  # noqa: E402
import obspy  # noqa: E402
import scipy.signal  # noqa: E402
from obspy.signal.trigger import classic_sta_lta, trigger_onset  # noqa: E402

ok = True


def claim(text, passed):
    global ok
    ok &= passed
    print(("[PASS] " if passed else "[FAIL] ") + text)


def swift_json(*args):
    proc = recorder(*args)
    if proc.returncode != 0:
        print(proc.stdout[-2000:], proc.stderr[-2000:])
        sys.exit(1)
    return json.loads([l for l in proc.stdout.splitlines() if l.startswith("{")][-1])


def main():
    swift = swift_json("rjob", "Tests/SeismoKitTests/Fixtures/rjob.csv")
    sos = scipy.signal.butter(4, (1.0, 20.0), btype="bandpass", fs=100.0, output="sos")
    for tr in obspy.read():
        ch = tr.stats.channel
        filtered = scipy.signal.sosfilt(sos, tr.data.astype(np.float64))
        ratio = classic_sta_lta(filtered, 50, 500)
        events = [[int(a), int(b)] for a, b in trigger_onset(ratio, 3.0, 1.5)]
        s = swift[ch]
        f_err = np.max(np.abs(np.array(s["filtered"]) - filtered)) / np.max(np.abs(filtered))
        r_err = np.max(np.abs(np.array(s["ratio"]) - ratio))
        claim(f"{ch}: band-pass matches SciPy (largest difference {f_err:.1e} of the peak), STA/LTA matches ObsPy "
              f"(largest difference {r_err:.1e}), triggers {s['events']} = ObsPy {events}",
              f_err < 1e-9 and r_err < 1e-9 and s["events"] == events)

    m = swift_json("measure", "500")
    print(json.dumps(m, indent=2))
    mag, dist = m["magnitudeError"], m["distanceErrorKm"]
    claim(f"{m['detected']} of {m['quakes']} simulated quakes triggered; none with a P wave at least 5 times the "
          f"noise was missed", m["quakes"] == 500 and m["strongButMissed"] == 0 and m["detectedWithoutMagnitude"] == 0)
    claim(f"magnitude error: mean {mag['meanAbs']:.2f}, worst {mag['worstAbs']:.2f} (README: mean 0.02, worst under 0.2)",
          mag["meanAbs"] < 0.025 and mag["worstAbs"] < 0.2)
    claim(f"distance error: mean {dist['meanAbs']:.1f} km, worst {dist['worstAbs']:.1f} km (README: worst under 3.5 km)",
          dist["worstAbs"] < 3.5)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
