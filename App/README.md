# PocketSeismo for iPhone

The SwiftUI app: it reads the motion sensor (CoreMotion, 100 samples per second, turned into up, north and east),
runs the live STA/LTA trigger from SeismoKit on every sample, and after each event runs the full analysis (P and S
picks, distance, magnitude) and lists the result.

**Not built: needs a Mac.** It was written where only Linux was available. The signal processing it uses
(SeismoKit, in `Sources/`) is built and tested on Linux; the app's own files (`MotionSource.swift`,
`SeismoModel.swift`, `ContentView.swift`) have never been compiled.

To build it on a Mac with Xcode 16 or newer:

```
brew install xcodegen
cd App
xcodegen
open PocketSeismo.xcodeproj
```

Pick your iPhone as the run target (the iOS Simulator has no motion sensor), set your own team under Signing
(a free Apple ID works for your own phone), and run.

Things to check on the first real run, because they could not be checked here:

- The turn from phone axes to earth axes in `MotionSource.swift` (transpose of the attitude matrix). Lay the phone
  flat and tap the table: the shaking should show on "up". Slide it north and south: it should show on "north".
- The sensor noise. The simulated quakes assume 0.003 m/s² of noise on each axis; read the STA/LTA and the trace
  with the phone still on a table to see what your phone really has.
