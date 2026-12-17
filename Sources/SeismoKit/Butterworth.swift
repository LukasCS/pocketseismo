import Foundation

/// One second-order section in transposed direct form II, the same form as `scipy.signal.sosfilt`:
/// y = b0 x + z1, z1 = b1 x - a1 y + z2, z2 = b2 x - a2 y.
public struct Biquad: Sendable, Equatable {
    public var b0, b1, b2, a1, a2: Double
    var z1 = 0.0
    var z2 = 0.0

    public init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }

    @inline(__always)
    public mutating func step(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    /// The gain of this section at a frequency, from its coefficients.
    public func gain(atHz f: Double, sampleRate fs: Double) -> Double {
        let w = 2 * Double.pi * f / fs
        let z1 = Complex.exp(i: -w), z2 = Complex.exp(i: -2 * w)
        let num = Complex(b0) + b1 * z1 + b2 * z2
        let den = Complex(1) + a1 * z1 + a2 * z2
        return (num / den).magnitude
    }

    mutating func reset() { z1 = 0; z2 = 0 }
}

/// A chain of second-order sections that filters one sample at a time, so it works on a live sensor stream.
public struct SectionFilter: Sendable {
    public private(set) var sections: [Biquad]

    public init(_ sections: [Biquad]) { self.sections = sections }

    public mutating func step(_ x: Double) -> Double {
        var y = x
        for i in sections.indices { y = sections[i].step(y) }
        return y
    }

    public mutating func run(_ xs: [Double]) -> [Double] { xs.map { step($0) } }

    public mutating func reset() { for i in sections.indices { sections[i].reset() } }

    /// Filters forwards and then backwards, which cancels the filter's time delay (like ObsPy's zerophase=True).
    /// Needs the whole window, so it is used after a trigger, for timing the arrivals, not on the live stream.
    public func zeroPhase(_ xs: [Double]) -> [Double] {
        var f = self
        f.reset()
        let forward = f.run(xs)
        f.reset()
        return Array(f.run(forward.reversed()).reversed())
    }

    public func gain(atHz f: Double, sampleRate fs: Double) -> Double {
        sections.reduce(1.0) { $0 * $1.gain(atHz: f, sampleRate: fs) }
    }
}

/// Digital Butterworth filters, designed the classical way: analog prototype poles on the unit circle, a frequency
/// transform (lowpass to highpass or bandpass) with pre-warped edges, then the bilinear transform. This is the same
/// design `scipy.signal.butter` makes, so the outputs can be compared sample by sample (tools/prove.py).
public enum Butterworth {
    public enum Band: Sendable {
        case lowpass(Double)
        case highpass(Double)
        case bandpass(Double, Double)
    }

    /// `order` is the prototype order: a bandpass of order 4 has 8 poles, like `butter(4, [f1, f2], 'bandpass')`.
    public static func design(order: Int, band: Band, sampleRate fs: Double) -> SectionFilter {
        precondition(order >= 1)
        let fs2 = 2 * fs
        func warp(_ f: Double) -> Double {
            precondition(f > 0 && f < fs / 2, "edge frequency must lie between 0 and half the sample rate")
            return fs2 * tan(Double.pi * f / fs)
        }
        // Analog prototype: poles exp(i pi (2k + n + 1) / 2n), k = 0 ..< n, gain 1, no finite zeros.
        let prototype = (0..<order).map { k in
            Complex.exp(i: Double.pi * Double(2 * k + order + 1) / Double(2 * order))
        }
        var poles: [Complex] = []
        var zeros: [Complex] = [] // finite analog zeros
        var gain = 1.0
        switch band {
        case .lowpass(let f):
            let wc = warp(f)
            poles = prototype.map { wc * $0 }
            gain = pow(wc, Double(order))
        case .highpass(let f):
            let wc = warp(f)
            poles = prototype.map { Complex(wc) / $0 }
            zeros = Array(repeating: Complex(0), count: order)
            var prodNegP = Complex(1)
            for p in prototype { prodNegP = prodNegP * Complex(-p.re, -p.im) }
            gain = 1 / prodNegP.re
        case .bandpass(let f1, let f2):
            let w1 = warp(f1), w2 = warp(f2)
            let bw = w2 - w1, w0sq = w1 * w2
            for p in prototype {
                let pb = bw * p
                let root = (pb * pb - Complex(4 * w0sq)).squareRoot
                poles.append(0.5 * (pb + root))
                poles.append(0.5 * (pb - root))
            }
            zeros = Array(repeating: Complex(0), count: order)
            gain = pow(bw, Double(order))
        }
        // Bilinear transform z = (2 fs + s) / (2 fs - s). Zeros at infinity land on z = -1.
        var numer = Complex(1), denom = Complex(1)
        for z in zeros { numer = numer * (Complex(fs2) - z) }
        for p in poles { denom = denom * (Complex(fs2) - p) }
        let digitalGain = gain * (numer / denom).re
        let zPoles = poles.map { (Complex(fs2) + $0) / (Complex(fs2) - $0) }
        var zZeros = zeros.map { (Complex(fs2) + $0) / (Complex(fs2) - $0) }
        zZeros += Array(repeating: Complex(-1), count: poles.count - zeros.count)
        return SectionFilter(sections(zeros: zZeros, poles: zPoles, gain: digitalGain))
    }

    /// Groups conjugate pole pairs (and pairs of real poles) into second-order sections. The overall gain goes
    /// into the first section.
    static func sections(zeros: [Complex], poles: [Complex], gain: Double) -> [Biquad] {
        let eps = 1e-12
        var pairs: [(Double, Double)] = [] // (a1, a2)
        var reals: [Double] = []
        for p in poles {
            if abs(p.im) <= eps * max(1, p.magnitude) { reals.append(p.re) }
            else if p.im > 0 { pairs.append((-2 * p.re, p.re * p.re + p.im * p.im)) }
        }
        var i = 0
        while i < reals.count {
            if i + 1 < reals.count {
                pairs.append((-(reals[i] + reals[i + 1]), reals[i] * reals[i + 1])); i += 2
            } else {
                pairs.append((-reals[i], 0)); i += 1
            }
        }
        // All zeros here are real (+1 or -1). Hand them out two per section, one per first-order section.
        var zs = zeros.map(\.re)
        var out: [Biquad] = []
        for (a1, a2) in pairs {
            let take = a2 == 0 ? 1 : 2
            let mine = Array(zs.prefix(take)); zs.removeFirst(min(take, zs.count))
            var b = (1.0, 0.0, 0.0)
            if mine.count == 2 { b = (1, -(mine[0] + mine[1]), mine[0] * mine[1]) }
            else if mine.count == 1 { b = (1, -mine[0], 0) }
            out.append(Biquad(b0: b.0, b1: b.1, b2: b.2, a1: a1, a2: a2))
        }
        out[0].b0 *= gain; out[0].b1 *= gain; out[0].b2 *= gain
        return out
    }
}
