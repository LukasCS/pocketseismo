"""Copies the page (web/) into site/, the folder GitHub Pages serves. The page plays back web/recording.json,
made by tools/record.py from a real run of the Swift code.

Usage: python tools/build_site.py
"""
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent


def build():
    site = ROOT / "site"
    if site.exists():
        shutil.rmtree(site)
    shutil.copytree(ROOT / "web", site)
    (site / ".nojekyll").write_text("", encoding="utf-8")
    return site


if __name__ == "__main__":
    print("built", build())
