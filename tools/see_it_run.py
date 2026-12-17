"""One command that builds PocketSeismo and checks that it really works. Prints each check; exit code 0 means
every check passed.

  1. the Swift tests pass (swift test): filter, STA/LTA and triggers against ObsPy on a real recording, the
     Wood-Anderson filter against its equation, and magnitude, distance and arrivals on simulated quakes
  2. a fresh run of the Swift code gives exactly the numbers in the page's recording (web/recording.json)
  3. the page builds into site/ and plays the recording in headless Chromium with no errors, shows the
     recording date, and shows the magnitude the Swift code found
  4. the numbers in the README hold in the recorded run

Usage: python tools/see_it_run.py [--shots]   (--shots also saves the 1280x800 pictures in shots/)
Needs: Swift 6 (or SWIFT_PREFIX, see tools/swift_tool.py); pip install playwright, then:
python -m playwright install chromium. Set BROWSER_CHECK_PREFIX to run the browser step inside a container.
"""
import contextlib
import http.server
import json
import os
import pathlib
import re
import shlex
import socketserver
import subprocess
import sys
import tempfile
import threading

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import build_site  # noqa: E402
from record import record  # noqa: E402
from swift_tool import run_swift  # noqa: E402

results = []


def check(name, ok, detail=""):
    results.append(ok)
    print(("[PASS] " if ok else "[FAIL] ") + name + (": " + detail if detail else ""), flush=True)
    return ok


class Quiet(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=str(ROOT / "site"), **k)

    def log_message(self, *a):
        pass


@contextlib.contextmanager
def serve():
    with socketserver.TCPServer(("127.0.0.1", 0), Quiet) as httpd:
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        try:
            yield f"http://127.0.0.1:{httpd.server_address[1]}/"
        finally:
            httpd.shutdown()


def strip_run_details(doc):
    return {k: v for k, v in doc.items() if k not in ("recordedAt", "platform", "swift")}


def main():
    shots = "--shots" in sys.argv
    proc = run_swift("test")
    text = proc.stdout + proc.stderr
    m = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", text)
    total, failed = (int(m[-1][0]), int(m[-1][1])) if m else (0, -1)
    check("Swift tests", proc.returncode == 0 and failed == 0 and total > 0, f"{total - max(failed, 0)} of {total} passed")

    recorded = json.loads((ROOT / "web/recording.json").read_text(encoding="utf-8"))
    with tempfile.TemporaryDirectory(dir=ROOT) as tmp:
        fresh = json.loads(record(pathlib.Path(tmp) / "fresh.json").read_text(encoding="utf-8"))
    same = strip_run_details(fresh) == strip_run_details(recorded)
    check("page's recording matches a fresh run of the Swift code", same,
          f"recorded {recorded['recordedAt']} with {recorded['swift']}")

    build_site.build()
    check("site/ built", (ROOT / "site/index.html").exists() and (ROOT / "site/recording.json").exists())

    prefix = shlex.split(os.environ.get("BROWSER_CHECK_PREFIX", "")) or [sys.executable]
    with serve() as url:
        cmd = prefix + (["python"] if prefix != [sys.executable] else []) + [str(ROOT / "tools/browser_check.py"), url]
        if shots:
            (ROOT / "shots").mkdir(exist_ok=True)
            cmd += ["--shots", str(ROOT / "shots")]
        b = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    lines = [l for l in b.stdout.splitlines() if l.startswith("{")]
    if not check("page plays in headless Chromium", b.returncode == 0 and bool(lines),
                 "no errors" if lines else (b.stdout + b.stderr)[-800:]):
        return finish()
    out = json.loads(lines[-1])
    check("no errors in the browser console", not out["errors"], "; ".join(out["errors"])[:300])
    day = recorded["recordedAt"][:10]
    check("page says it is a recording of a real run, with the date", "Recording of a real run" in out["banner"] and day in out["banner"], day)
    sc = recorded["scenarios"][1]
    shown = out["end"].get("magnitude")
    check("page shows the magnitude the Swift code found", shown == sc["magnitude"] and abs(shown - sc["truth"]["magnitude"]) <= 0.1,
          f"shown {shown}, true {sc['truth']['magnitude']}")
    check("nothing is shown before the quake, the trigger after it", not out["beforeQuake"]["triggered"] and out["end"]["triggered"])
    check("Play moves the time forward", out["afterPlay"]["time"] > 1, f"{out['afterPlay']['time']} s after 1.5 s at 4x")
    check("traces are drawn, not blank", out["colours"] > 20, f"{out['colours']} distinct colours in a pixel sample")

    m = recorded["measure"]
    check("README numbers hold in the recorded run",
          m["quakes"] == 500 and m["strongButMissed"] == 0 and m["magnitudeError"]["worstAbs"] < 0.2
          and m["magnitudeError"]["meanAbs"] < 0.03 and m["distanceErrorKm"]["worstAbs"] < 3.5,
          f"{m['detected']} of {m['quakes']} detected, magnitude error mean {m['magnitudeError']['meanAbs']}, "
          f"worst {m['magnitudeError']['worstAbs']}")
    return finish()


def finish():
    print(f"{sum(results)} of {len(results)} checks passed")
    sys.exit(0 if all(results) else 1)


if __name__ == "__main__":
    main()
