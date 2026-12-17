"""Writes the real recording used by the tests and its reference results from ObsPy.

The recording is ObsPy's own example data: station RJOB of the Bavarian seismic network (BW), three axes
(EHZ, EHN, EHE), 100 samples per second, 30 s from 2009-08-24 00:20:03 UTC, with a quake starting at about 5 s.
Values are counts from a velocity sensor. This script stores the raw counts, ObsPy's band-pass output and STA/LTA,
and its trigger times, so the Swift tests can check against them without Python.

Usage: python tools/export_rjob.py Tests/SeismoKitTests/Fixtures
Needs: pip install obspy==1.4.2 "setuptools<81"
"""
import json
import pathlib
import sys
import warnings

warnings.filterwarnings("ignore")
import numpy as np  # noqa: E402
import obspy  # noqa: E402
import scipy.signal  # noqa: E402
from obspy.signal.trigger import classic_sta_lta, trigger_onset  # noqa: E402

FS = 100.0
BAND = (1.0, 20.0)
ORDER = 4
NSTA, NLTA = 50, 500  # 0.5 s and 5 s: the recording is only 30 s long
ON, OFF = 3.0, 1.5


def main(out_dir):
    out = pathlib.Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    st = obspy.read()
    sos = scipy.signal.butter(ORDER, BAND, btype="bandpass", fs=FS, output="sos")
    ref = {"source": "ObsPy %s example data (obspy.read()), station BW.RJOB" % obspy.__version__,
           "start": str(st[0].stats.starttime), "sampleRate": FS, "band": BAND, "order": ORDER,
           "nsta": NSTA, "nlta": NLTA, "on": ON, "off": OFF, "channels": {}}
    lines = ["EHZ,EHN,EHE"]
    for i in range(st[0].stats.npts):
        lines.append(",".join(repr(float(tr.data[i])) for tr in st))
    (out / "rjob.csv").write_text("\n".join(lines) + "\n", encoding="utf-8")
    for tr in st:
        x = tr.data.astype(np.float64)
        filtered = scipy.signal.sosfilt(sos, x)
        ratio = classic_sta_lta(filtered, NSTA, NLTA)
        events = [[int(a), int(b)] for a, b in trigger_onset(ratio, ON, OFF)]
        ref["channels"][tr.stats.channel] = {
            "filtered": [float(v) for v in filtered],
            "ratio": [float(v) for v in ratio],
            "events": events,
        }
    (out / "rjob-obspy.json").write_text(json.dumps(ref), encoding="utf-8")
    for ch, r in ref["channels"].items():
        print(ch, "events", r["events"], "max ratio %.3f" % max(r["ratio"]))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "Tests/SeismoKitTests/Fixtures")
