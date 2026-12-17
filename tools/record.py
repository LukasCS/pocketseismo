"""Runs the Swift code and saves its output as web/recording.json, the file the web page plays back.

Usage: python tools/record.py
"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from swift_tool import ROOT, recorder, swift_version  # noqa: E402


def record(out_path):
    proc = recorder("replay", str(out_path), "Tests/SeismoKitTests/Fixtures/rjob.csv",
                    env_extra={"SWIFT_VERSION_TEXT": swift_version()})
    if proc.returncode != 0:
        print(proc.stdout[-3000:], proc.stderr[-3000:])
        raise SystemExit("seismo-record failed")
    return out_path


if __name__ == "__main__":
    print("wrote", record(ROOT / "web/recording.json"))
