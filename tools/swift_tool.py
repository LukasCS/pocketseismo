"""Finds Swift and runs the package's commands. Set SWIFT_PREFIX to run Swift through a wrapper, for example a
script that runs the official swift Docker image; otherwise `swift` must be on PATH."""
import os
import pathlib
import shlex
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def swift_command():
    prefix = os.environ.get("SWIFT_PREFIX")
    if prefix:
        return shlex.split(prefix) + ["swift"]
    exe = shutil.which("swift")
    if not exe:
        sys.exit("swift not found: install Swift 6 (swift.org) or set SWIFT_PREFIX")
    return [exe]


def run_swift(*args, env_extra=None, capture=True):
    env = dict(os.environ)
    env.update(env_extra or {})
    return subprocess.run(swift_command() + list(args), cwd=ROOT, env=env, capture_output=capture, text=True,
                          encoding="utf-8", errors="replace")


def swift_version():
    out = run_swift("--version").stdout + run_swift("--version").stderr
    for line in out.splitlines():
        if "Swift version" in line:
            return "Swift " + line.split("Swift version", 1)[1].split("(")[0].strip()
    return "Swift (version unknown)"


def recorder(*args, env_extra=None):
    """Runs the seismo-record command, built in release mode."""
    return run_swift("run", "-c", "release", "seismo-record", *args, env_extra=env_extra)
