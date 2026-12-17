PocketSeismo - a phone earthquake detector that triggers on shaking, times the P and S waves and estimates the magnitude | Swift, SwiftUI, CoreMotion

- Built a Swift package for seismic signal processing (Butterworth filters, STA/LTA trigger, AIC arrival picker, Wood-Anderson local magnitude) that matches SciPy and ObsPy to within 1e-11 on a real seismograph recording, with identical trigger times.
- Measured it on 500 simulated quakes of magnitude 4 to 6: magnitude error mean 0.02 and worst 0.19, distance error mean 0.8 km, and no strong quake missed.
- Wrote 14 Swift tests that run on Linux, a SwiftUI and CoreMotion iPhone app on the same package, and a replay page that passes 11 of 11 checks in headless Chromium.

Skills: Swift, Swift Package Manager, SwiftUI, CoreMotion, digital signal processing, seismology, Python, ObsPy, SciPy, Playwright, GitHub Actions
