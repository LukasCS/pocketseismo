import Foundation

/// A Wood-Anderson seismograph simulated from ground acceleration. The standard instrument (IASPEI 2013) has a
/// natural period of 0.8 s and damping 0.7 of critical; with a static magnification of 1, its trace from ground
/// displacement u is H(s) = s^2 / (s^2 + 2 h w0 s + w0^2). Ground acceleration is s^2 u, so from acceleration the
/// trace is simply 1 / (s^2 + 2 h w0 s + w0^2): one second-order section after the bilinear transform.
public enum WoodAnderson {
    public static let period = 0.8
    public static let damping = 0.7

    public static func filter(sampleRate fs: Double) -> SectionFilter {
        let w0 = 2 * Double.pi / period
        let h = damping
        // Bilinear transform with s = K (1 - z^-1) / (1 + z^-1), pre-warped so the natural frequency is exact.
        let k = w0 / tan(w0 / (2 * fs))
        let a0 = k * k + 2 * h * w0 * k + w0 * w0
        let a1 = (2 * w0 * w0 - 2 * k * k) / a0
        let a2 = (k * k - 2 * h * w0 * k + w0 * w0) / a0
        let g = 1 / a0
        return SectionFilter([Biquad(b0: g, b1: 2 * g, b2: g, a1: a1, a2: a2)])
    }

    /// The instrument's gain from acceleration (m/s^2) to trace (m), worked out from H(s) on paper rather than from
    /// the digital filter: 1 / |w0^2 - w^2 + 2 i h w0 w|. Used to make simulated quakes of a known magnitude.
    public static func analogGain(atHz f: Double) -> Double {
        let w0 = 2 * Double.pi / period, w = 2 * Double.pi * f
        let re = w0 * w0 - w * w, im = 2 * damping * w0 * w
        return 1 / (re * re + im * im).squareRoot()
    }
}

/// Local magnitude from the IASPEI 2013 standard formula (Hutton and Boore 1987 distance correction):
/// ML = log10(A) + 1.11 log10(R) + 0.00189 R - 2.09, with A the largest Wood-Anderson amplitude in nanometres
/// (static magnification 1) and R the distance to the hypocentre in km. Valid for R up to about 1000 km.
public enum LocalMagnitude {
    public static func ml(amplitudeNm a: Double, distanceKm r: Double) -> Double {
        log10(a) + 1.11 * log10(r) + 0.00189 * r - 2.09
    }

    /// The amplitude a quake of magnitude `ml` makes at distance `r`, the formula above solved for A.
    public static func amplitudeNm(ml: Double, distanceKm r: Double) -> Double {
        pow(10, ml - 1.11 * log10(r) - 0.00189 * r + 2.09)
    }

    /// Distance to the hypocentre from the time between the P and S arrivals, for crustal speeds of 6.0 km/s (P)
    /// and 3.5 km/s (S): R = dt * vp * vs / (vp - vs) = 8.4 km per second of S-P time.
    public static let vp = 6.0
    public static let vs = 3.5
    public static func distanceKm(sMinusP dt: Double) -> Double { dt * vp * vs / (vp - vs) }
}
