# PocketSeismo

A phone-sized seismometer in Swift. It takes the shaking a phone's motion sensor feels, decides whether a quake
started (band-pass filter and STA/LTA trigger), times the P and S waves, works out the distance from the time
between them, and estimates the local magnitude the way a seismological agency does (Wood-Anderson amplitude,
IASPEI 2013 formula).

**See it:** https://lukascs.github.io/pocketseismo/ — a replay page. It plays back the saved output of a real run
of the Swift code (made on Linux with Swift 6.2.4 on 2026-12-17) on a real seismograph recording and on simulated
quakes. The page says so at the top. It does not run Swift in the browser (see "Not run yet").

## Why this proves Swift

- **A real Swift package** (`Sources/SeismoKit`): Butterworth filter design (bilinear transform, second-order
  sections), a streaming STA/LTA, an AIC arrival picker, a Wood-Anderson seismograph simulation and the IASPEI
  magnitude formula. No Apple frameworks, so it builds and is tested on Linux with `swift test`, and the iPhone app
  uses it unchanged.
- **Checked against the reference tools seismologists use:** on a real recording, the Swift band-pass agrees with
  SciPy and the Swift STA/LTA with ObsPy to about 1e-12, and the trigger times are identical.
- **Checked against physics, not against itself:** the simulated quakes are sized by solving the Wood-Anderson
  instrument's equation directly (Runge-Kutta, 0.1 ms steps), independent of the digital filters being tested.
- **SwiftUI and CoreMotion app** (`App/`): live trace, trigger level and a list of detected quakes.

## Run it with one command

```
python tools/see_it_run.py
```

It runs the Swift tests, runs the Swift code again and checks that it gives exactly the numbers in the page's
recording, builds `site/`, plays the page in headless Chromium and checks what it shows. It prints each check and
exits with 0 only if every check passes. Add `--shots` to save the screenshots in `shots/`.

Needs Swift 6 (swift.org; on Windows use WSL or the official `swift` Docker image), Python 3.10 or newer, then once:

```
python -m pip install playwright==1.66.0
python -m playwright install chromium
```

If Swift runs through a wrapper, such as a script that starts the official `swift:6.2` Docker image, set
`SWIFT_PREFIX` to that script (see `tools/swift_tool.py`). To make a new recording for the page:
`python tools/record.py`, then `python tools/build_site.py`.

## Measured numbers

| What | Result | Command that measures it |
|---|---|---|
| Swift tests | 14 of 14 pass | `python tools/see_it_run.py` (runs `swift test`) |
| Band-pass (1 to 20 Hz, order 4) against SciPy, real RJOB recording, 3 axes | largest difference 9e-13 of the peak | `python tools/prove.py` |
| STA/LTA (0.5 s / 5 s) against ObsPy `classic_sta_lta`, same recording | largest difference 6e-12; trigger times identical on all 3 axes (quake at 4.99 s) | `python tools/prove.py` |
| 500 simulated quakes, magnitude 4 to 6, 10 to 120 km away | 284 triggered; none with a P wave at least 5 times the sensor noise was missed | `python tools/prove.py` |
| Magnitude error on those 284 | mean 0.02, worst 0.19 | `python tools/prove.py` |
| Distance error (from the S−P time) | mean 0.8 km, worst 3.3 km | `python tools/prove.py` |
| Replay page in headless Chromium | 11 of 11 checks pass | `python tools/see_it_run.py` |

`tools/prove.py` needs `pip install obspy==1.4.2 "setuptools<81"`. It computes the ObsPy and SciPy results fresh
and exits with 1 if any number above does not hold.

What the simulated quakes assume, so the numbers can be judged: the phone lies flat; the sensor noise is
0.003 m/s² on each axis (white); the P wave is a 5 to 8 Hz sine mostly on the vertical axis and the S wave a 1.5 to
3 Hz sine across the path, three times stronger than P; the crust has P at 6.0 km/s and S at 3.5 km/s, which is
also what the distance formula assumes. Real quakes are messier than this, so these numbers show that the code is
right, not how well a phone does in a real quake.

## The real recording

ObsPy's example data (`obspy.read()` with no arguments, ObsPy 1.4.2): station RJOB of the Bavarian seismic network
(BW), three axes, 100 samples per second, 30 s from 2009-08-24 00:20:03 UTC, from a velocity seismometer (counts).
`tools/export_rjob.py` stores it with ObsPy's results in `Tests/SeismoKitTests/Fixtures/`. It is used for the
filter and trigger checks only: the distance of that quake is not known from the recording, so no magnitude is
claimed for it.

## Tested versions

| Tool | Version |
|---|---|
| Swift | 6.2.4 (official Docker image `swift:6.2`, Ubuntu, x86_64) |
| Python | 3.13.18 |
| ObsPy / SciPy / NumPy | 1.4.2 / 1.18.1 / 2.5.5 |
| Playwright (Python) | 1.66.0, with Chromium 160.0.8195.19 |
| Docker (runs the swift:6.2 and Playwright images here) | 29.10.1 |

## Not run yet

- **SwiftWasm, so the page would run the Swift code in the tab:** the Swift WebAssembly SDK is downloaded from
  download.swift.org, which answered 403 where this repository was made. So the page is a replay of a recorded run,
  labelled as one. With the SDK installed (`swift sdk install`, see swift.org's WebAssembly guide), SeismoKit has
  no dependencies that would stop it compiling for wasm32.
- **The iPhone app** (`App/`): not built, needs a Mac with Xcode. See `App/README.md`. The `iphone-app` job in
  `.github/workflows/ci.yml` builds it without signing on GitHub's macOS runner.
- **A quake felt by a real phone:** nothing here has run on a phone.
- **Recordings from IRIS/EarthScope or USGS:** their data services answered 403 where this was made; the real
  recording used instead is ObsPy's example data, above.
- **CI on GitHub** (`.github/workflows/ci.yml`): written, not run yet, because the repository is not on GitHub yet.

## Sources

- STA/LTA: Allen (1978), "Automatic earthquake recognition and timing from single traces"; the batch rule follows
  ObsPy's `classic_sta_lta` and `trigger_onset`.
- AIC picker: Maeda (1985), "A method for reading and checking phase times in autoprocessing system of seismic wave data".
- Local magnitude: IASPEI (2013), "Summary of magnitude working group recommendations on standard procedures for
  determining earthquake magnitudes from digital data"; distance term from Hutton and Boore (1987).
- Wood-Anderson standard: natural period 0.8 s, damping 0.7, static magnification 1 for the IASPEI formula.

## Layout

| Folder | What it is |
|---|---|
| `Sources/SeismoKit/` | The signal processing (filters, trigger, picker, magnitude, simulated quakes) |
| `Sources/seismo-record/` | Command that runs SeismoKit and writes JSON: the page's recording, measurements, the RJOB check |
| `Tests/SeismoKitTests/` | The Swift tests and the real recording with ObsPy's results |
| `App/` | The SwiftUI iPhone app (not built here) |
| `web/` | The replay page and `recording.json`; `tools/build_site.py` copies it to `site/` |
| `site/` | The built page, as served on GitHub Pages |
| `tools/` | `see_it_run.py`, `prove.py`, `record.py`, `export_rjob.py` |
| `shots/` | Screenshots of the page in Chromium, 1280x800 |

## Licence

MIT, see `LICENSE`. The RJOB recording comes from ObsPy's example data (ObsPy is LGPL-3.0).

## Screenshots

![Real recording rjob](shots/1-real-recording-rjob.png)

![Simulated m5 trigger](shots/2-simulated-m5-trigger.png)

![Simulated m5 result](shots/3-simulated-m5-result.png)

![Simulated m58 95km](shots/4-simulated-m58-95km.png)
