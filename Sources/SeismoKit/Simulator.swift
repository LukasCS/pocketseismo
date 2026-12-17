import Foundation

/// A small seeded random generator (SplitMix64), so every simulated quake can be made again exactly.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Normally distributed number (Box-Muller).
    public mutating func gaussian() -> Double {
        let u1 = max(Double.random(in: 0..<1, using: &self), 1e-300)
        let u2 = Double.random(in: 0..<1, using: &self)
        return (-2 * log(u1)).squareRoot() * cos(2 * Double.pi * u2)
    }
}

/// Simulated shaking of a phone lying on a table during a quake. Simple on purpose, so the true answer is known:
/// a P wave (mostly vertical, higher pitch) and then an S wave (horizontal, lower pitch), each a sine wave inside a
/// smooth envelope, plus white sensor noise and gravity.
///
/// The size is set so that a real Wood-Anderson seismograph would read the amplitude that the IASPEI formula gives
/// for this magnitude and distance. "Would read" is worked out by solving the instrument's equation
/// x'' + 2 h w0 x' + w0^2 x = a(t) with fourth-order Runge-Kutta steps of 0.1 ms on the noise-free motion. That is
/// independent of the 100-per-second digital filters the analyzer uses, so the analyzer has to find the magnitude
/// by itself.
public struct SimulatedQuake: Sendable, Codable, Equatable {
    public var magnitude: Double
    public var distanceKm: Double
    public var sFrequencyHz: Double
    public var pFrequencyHz: Double
    public var azimuthDegrees: Double     // direction the S wave shakes, from north
    public var noiseRms: Double           // sensor noise on each axis, m/s^2 (0.003 is typical of a phone)
    public var pArrivalSeconds = 15.0
    public var durationSeconds = 60.0
    public var sampleRate = 100.0
    public var seed: UInt64

    public init(magnitude: Double, distanceKm: Double, sFrequencyHz: Double = 2, pFrequencyHz: Double = 6,
                azimuthDegrees: Double = 30, noiseRms: Double = 0.003, seed: UInt64 = 1) {
        self.magnitude = magnitude; self.distanceKm = distanceKm; self.sFrequencyHz = sFrequencyHz
        self.pFrequencyHz = pFrequencyHz; self.azimuthDegrees = azimuthDegrees; self.noiseRms = noiseRms
        self.seed = seed
    }

    public var sArrivalSeconds: Double { pArrivalSeconds + distanceKm / LocalMagnitude.distanceKm(sMinusP: 1) }

    /// A random quake for tests and measurements: magnitude 4.0 to 6.0, 10 to 120 km away.
    public static func random(seed: UInt64, noiseRms: Double = 0.003) -> SimulatedQuake {
        var g = SplitMix64(seed: seed &* 7919 &+ 17)
        return SimulatedQuake(magnitude: Double.random(in: 4.0...6.0, using: &g),
                              distanceKm: Double.random(in: 10...120, using: &g),
                              sFrequencyHz: Double.random(in: 1.5...3.0, using: &g),
                              pFrequencyHz: Double.random(in: 5...8, using: &g),
                              azimuthDegrees: Double.random(in: 0..<360, using: &g),
                              noiseRms: noiseRms, seed: seed)
    }

    /// Noise-free ground acceleration (up, north, east) at time t, for an S wave of peak `aS` m/s^2.
    func motion(_ t: Double, aS: Double, phaseP: Double, phaseS: Double) -> (Double, Double, Double) {
        let aP = 0.3 * aS
        let az = azimuthDegrees * Double.pi / 180
        let tp = t - pArrivalSeconds, ts = t - sArrivalSeconds
        let p = aP * envelope(tp, rise: 0.2, flat: max(0.5, sArrivalSeconds - pArrivalSeconds), decay: 2)
            * sin(2 * Double.pi * pFrequencyHz * tp + phaseP)
        let s = aS * envelope(ts, rise: 0.5, flat: 4, decay: 3) * sin(2 * Double.pi * sFrequencyHz * ts + phaseS)
        // P shakes up and down and a little along the path; S shakes across the path.
        return (p + 0.1 * s, 0.3 * p * sin(az) + s * cos(az), -0.3 * p * cos(az) + s * sin(az))
    }

    private func phases() -> (Double, Double) {
        var g = SplitMix64(seed: seed ^ 0xA5A5_5A5A)
        return (Double.random(in: 0..<(2 * Double.pi), using: &g), Double.random(in: 0..<(2 * Double.pi), using: &g))
    }

    /// Largest horizontal (vector) trace of an analog Wood-Anderson seismograph, magnification 1, in metres, for an
    /// S wave of peak `aS` m/s^2. Fourth-order Runge-Kutta with steps of 0.1 ms, from 1 s before P to the end.
    public func analogWoodAndersonPeak(aS: Double) -> Double {
        let (phaseP, phaseS) = phases()
        let w0 = 2 * Double.pi / WoodAnderson.period, h = WoodAnderson.damping
        let dt = 1e-4
        // State: north x, v and east x, v.
        var xn = 0.0, vn = 0.0, xe = 0.0, ve = 0.0
        func f(_ t: Double, _ x: Double, _ v: Double, axis: Int) -> (Double, Double) {
            let m = motion(t, aS: aS, phaseP: phaseP, phaseS: phaseS)
            let a = axis == 0 ? m.1 : m.2
            return (v, a - 2 * h * w0 * v - w0 * w0 * x)
        }
        func rk4(_ t: Double, _ x: inout Double, _ v: inout Double, axis: Int) {
            let k1 = f(t, x, v, axis: axis)
            let k2 = f(t + dt / 2, x + dt / 2 * k1.0, v + dt / 2 * k1.1, axis: axis)
            let k3 = f(t + dt / 2, x + dt / 2 * k2.0, v + dt / 2 * k2.1, axis: axis)
            let k4 = f(t + dt, x + dt * k3.0, v + dt * k3.1, axis: axis)
            x += dt / 6 * (k1.0 + 2 * k2.0 + 2 * k3.0 + k4.0)
            v += dt / 6 * (k1.1 + 2 * k2.1 + 2 * k3.1 + k4.1)
        }
        var peak = 0.0
        let steps = Int(((durationSeconds - pArrivalSeconds + 1) / dt).rounded())
        for k in 0..<steps {
            let t = pArrivalSeconds - 1 + Double(k) * dt
            rk4(t, &xn, &vn, axis: 0)
            rk4(t, &xe, &ve, axis: 1)
            peak = max(peak, (xn * xn + xe * xe).squareRoot())
        }
        return peak
    }

    /// Peak S-wave acceleration (m/s^2) that makes the analog Wood-Anderson peak equal the IASPEI amplitude for
    /// this magnitude and distance. The instrument is linear, so one run at 1 m/s^2 gives the scale.
    public var sAmplitude: Double {
        LocalMagnitude.amplitudeNm(ml: magnitude, distanceKm: distanceKm) * 1e-9 / analogWoodAndersonPeak(aS: 1)
    }

    public func recording() -> Recording {
        recording(aS: sAmplitude)
    }

    public func recording(aS: Double) -> Recording {
        var g = SplitMix64(seed: seed)
        let (phaseP, phaseS) = phases()
        let n = Int(durationSeconds * sampleRate)
        var up = [Double](repeating: 0, count: n), north = up, east = up
        for i in 0..<n {
            let m = motion(Double(i) / sampleRate, aS: aS, phaseP: phaseP, phaseS: phaseS)
            up[i] = 9.81 + m.0 + noiseRms * g.gaussian()
            north[i] = m.1 + noiseRms * g.gaussian()
            east[i] = m.2 + noiseRms * g.gaussian()
        }
        return Recording(sampleRate: sampleRate, up: up, north: north, east: east)
    }

    private func envelope(_ t: Double, rise: Double, flat: Double, decay: Double) -> Double {
        if t < 0 { return 0 }
        if t < rise { return 0.5 - 0.5 * cos(Double.pi * t / rise) }
        if t < rise + flat { return 1 }
        return exp(-(t - rise - flat) / decay)
    }
}
