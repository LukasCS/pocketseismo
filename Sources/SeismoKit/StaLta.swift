import Foundation

/// Classic STA/LTA (short-term average over long-term average of the squared signal), the event detector used in
/// seismology since Allen (1978). The batch version follows ObsPy's `classic_sta_lta` exactly, including its zeros
/// for the first `longWindow - 1` samples; the streaming version gives the same numbers one sample at a time.
public enum StaLta {
    public static func classic(_ x: [Double], shortWindow nsta: Int, longWindow nlta: Int) -> [Double] {
        precondition(nsta >= 1 && nlta > nsta)
        var stream = Stream(shortWindow: nsta, longWindow: nlta)
        return x.map { stream.step($0) }
    }

    public struct Stream: Sendable {
        public let shortWindow: Int
        public let longWindow: Int
        private var ring: [Double]
        private var count = 0
        private var shortSum = 0.0
        private var longSum = 0.0

        public init(shortWindow: Int, longWindow: Int) {
            precondition(shortWindow >= 1 && longWindow > shortWindow)
            self.shortWindow = shortWindow
            self.longWindow = longWindow
            ring = Array(repeating: 0, count: longWindow)
        }

        /// Takes the next sample and returns STA/LTA at that sample (0 until a full long window has been seen).
        public mutating func step(_ x: Double) -> Double {
            let e = x * x
            let slot = count % longWindow
            let leavingLong = count >= longWindow ? ring[slot] : 0
            let leavingShort = count >= shortWindow ? ring[(count - shortWindow) % longWindow] : 0
            ring[slot] = e
            shortSum += e - leavingShort
            longSum += e - leavingLong
            count += 1
            // Re-add from the buffer now and then so rounding errors from the running sums cannot build up.
            if count % (64 * longWindow) == 0 { resum() }
            if count < longWindow { return 0 }
            let lta = max(longSum / Double(longWindow), Double.leastNormalMagnitude)
            return (shortSum / Double(shortWindow)) / lta
        }

        private mutating func resum() {
            longSum = ring.reduce(0, +)
            shortSum = 0
            for k in 0..<shortWindow { shortSum += ring[(count - 1 - k + longWindow * 2) % longWindow] }
        }
    }
}

/// Turns an STA/LTA series into events: an event starts at the first sample above `on` and ends at the last
/// sample above `off`. The same rule as ObsPy's `trigger_onset` without a maximum length.
public enum Trigger {
    public struct Event: Sendable, Equatable {
        public let on: Int
        public let off: Int
    }

    public static func events(_ ratio: [Double], on: Double, off: Double) -> [Event] {
        precondition(on > off)
        var out: [Event] = []
        var start: Int? = nil
        for (i, r) in ratio.enumerated() {
            if let s = start {
                if r <= off { out.append(Event(on: s, off: i - 1)); start = nil }
            } else if r > on {
                start = i
            }
        }
        if let s = start { out.append(Event(on: s, off: ratio.count - 1)) }
        return out
    }
}
