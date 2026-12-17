import Foundation

/// Three-axis acceleration in a fixed earth frame (as the phone app gets it after rotating by the attitude):
/// up, north and east, in m/s^2, at one sample rate. Gravity may still be in `up`; the filters remove it.
public struct Recording: Sendable {
    public var sampleRate: Double
    public var up: [Double]
    public var north: [Double]
    public var east: [Double]

    public init(sampleRate: Double, up: [Double], north: [Double], east: [Double]) {
        precondition(up.count == north.count && up.count == east.count)
        self.sampleRate = sampleRate; self.up = up; self.north = north; self.east = east
    }

    public var count: Int { up.count }
}

/// Settings for detecting and measuring a quake. The defaults suit a phone accelerometer at 100 samples per second.
public struct DetectorSettings: Sendable {
    public var bandLowHz = 1.0
    public var bandHighHz = 20.0
    public var filterOrder = 4
    public var shortWindowSeconds = 0.5
    public var longWindowSeconds = 10.0
    public var triggerOn = 4.0
    public var triggerOff = 1.5

    public init() {}
}

/// What PocketSeismo found in one recording.
public struct QuakeReport: Sendable {
    public var ratio: [Double]               // STA/LTA of the filtered vertical axis
    public var filteredUp: [Double]
    public var events: [Trigger.Event]
    public var pIndex: Int?                  // P arrival (refined with AIC)
    public var sIndex: Int?                  // S arrival (AIC on the horizontal axes)
    public var distanceKm: Double?
    public var woodAndersonNm: Double?       // largest horizontal Wood-Anderson amplitude, nm
    public var magnitude: Double?
    public var peakAcceleration: Double      // largest horizontal ground acceleration after filtering, m/s^2
}

public enum QuakeAnalyzer {
    public static func analyze(_ rec: Recording, settings s: DetectorSettings = DetectorSettings()) -> QuakeReport {
        let fs = rec.sampleRate
        func band() -> SectionFilter {
            Butterworth.design(order: s.filterOrder, band: .bandpass(s.bandLowHz, s.bandHighHz), sampleRate: fs)
        }
        var fz = band(), fn = band(), fe = band()
        let z = fz.run(rec.up), n = fn.run(rec.north), e = fe.run(rec.east)
        let ratio = StaLta.classic(z, shortWindow: Int((s.shortWindowSeconds * fs).rounded()),
                                   longWindow: Int((s.longWindowSeconds * fs).rounded()))
        let events = Trigger.events(ratio, on: s.triggerOn, off: s.triggerOff)
        var peak = 0.0
        for i in 0..<rec.count { peak = max(peak, (n[i] * n[i] + e[i] * e[i]).squareRoot()) }
        var report = QuakeReport(ratio: ratio, filteredUp: z, events: events, pIndex: nil, sIndex: nil,
                                 distanceKm: nil, woodAndersonNm: nil, magnitude: nil, peakAcceleration: peak)
        guard let first = events.first else { return report }

        // Arrival times are measured on a zero-phase copy of the band-pass (the live filter delays the signal by
        // about a tenth of a second).
        let timing = band()
        let zt = timing.zeroPhase(rec.up), nt = timing.zeroPhase(rec.north), et = timing.zeroPhase(rec.east)

        // P: the trigger fires after the onset, up to a few seconds later when the P wave is barely above the
        // noise; AIC on the 5 s before the trigger and 0.5 s after it.
        let p0 = max(0, first.on - Int(5 * fs)), p1 = min(rec.count, first.on + Int(0.5 * fs))
        let p = AicPicker.pick(Array(zt[p0..<p1])).map { p0 + $0 } ?? first.on
        report.pIndex = p

        // S: on the horizontal axes, between 0.5 s after P and the largest horizontal shaking.
        let h = (0..<rec.count).map { nt[$0] * nt[$0] + et[$0] * et[$0] }
        let searchEnd = min(rec.count, p + Int(120 * fs))
        let start = min(searchEnd - 1, p + Int(0.5 * fs))
        var maxAt = start
        for i in start..<searchEnd where h[i] > h[maxAt] { maxAt = i }
        if maxAt - start >= Int(0.3 * fs) {
            if let sRel = AicPicker.pick(channels: [Array(nt[start...maxAt]), Array(et[start...maxAt])]) {
                let sIdx = start + sRel
                report.sIndex = sIdx
                report.distanceKm = LocalMagnitude.distanceKm(sMinusP: Double(sIdx - p) / fs)
            }
        }

        // Wood-Anderson amplitude: vector of the two horizontal traces, from 0.5 s before P to the end. The input
        // is the raw acceleration minus its average over the quiet seconds before P (baseline correction, which
        // removes any tilt or gravity on the horizontal axes). A high-pass filter here would change the peak of a
        // sharp S wave by up to 12%, because the Wood-Anderson response is largest below 1.25 Hz.
        let q0 = max(0, p - Int(10 * fs)), q1 = max(q0 + 1, p - Int(0.5 * fs))
        func baseline(_ x: [Double]) -> [Double] {
            let mean = x[q0..<q1].reduce(0, +) / Double(q1 - q0)
            return x.map { $0 - mean }
        }
        var wn = WoodAnderson.filter(sampleRate: fs), we = WoodAnderson.filter(sampleRate: fs)
        let wan = wn.run(baseline(rec.north)), wae = we.run(baseline(rec.east))
        var amp = 0.0
        for i in max(0, p - Int(0.5 * fs))..<rec.count {
            amp = max(amp, (wan[i] * wan[i] + wae[i] * wae[i]).squareRoot())
        }
        report.woodAndersonNm = amp * 1e9
        if let r = report.distanceKm, amp > 0 {
            report.magnitude = LocalMagnitude.ml(amplitudeNm: amp * 1e9, distanceKm: r)
        }
        return report
    }
}
