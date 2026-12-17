import XCTest
@testable import SeismoKit

final class TriggerTests: XCTestCase {
    /// The Swift STA/LTA and trigger against ObsPy's classic_sta_lta and trigger_onset on the real recording.
    func testStaLtaAndTriggersMatchObsPyOnRealRecording() {
        let fx = RjobFixture.shared
        for (channel, ref) in fx.reference.channels {
            let ratio = StaLta.classic(ref.filtered, shortWindow: fx.reference.nsta, longWindow: fx.reference.nlta)
            XCTAssertLessThan(maxDiff(ratio, ref.ratio), 1e-9, channel)
            let events = Trigger.events(ratio, on: fx.reference.on, off: fx.reference.off).map { [$0.on, $0.off] }
            XCTAssertEqual(events, ref.events, channel)
        }
    }

    func testQuakeStartsAtAboutFiveSecondsOnEveryAxis() {
        let fx = RjobFixture.shared
        for (_, ref) in fx.reference.channels {
            XCTAssertEqual(ref.events.first?.first, 499) // 4.99 s after 00:20:03 UTC
        }
    }

    func testStreamingEqualsBatchOverLongInput() {
        var g = SplitMix64(seed: 3)
        let x = (0..<200_000).map { _ in g.gaussian() * (1 + 1e6 * Double.random(in: 0..<1, using: &g)) }
        var s = StaLta.Stream(shortWindow: 50, longWindow: 1000)
        let streamed = x.map { s.step($0) }
        // Independent slow version: sums over the windows each time.
        for i in stride(from: 999, to: x.count, by: 9973) {
            let sta = x[(i - 49)...i].reduce(0) { $0 + $1 * $1 } / 50
            let lta = x[(i - 999)...i].reduce(0) { $0 + $1 * $1 } / 1000
            XCTAssertEqual(streamed[i], sta / lta, accuracy: 1e-9 * sta / lta)
        }
        XCTAssertEqual(streamed[998], 0)
    }

    func testTriggerOnOff() {
        let r = [0, 1, 5, 6, 2, 1.2, 0.5, 5, 5]
        XCTAssertEqual(Trigger.events(r, on: 4, off: 1.5), [Trigger.Event(on: 2, off: 4), Trigger.Event(on: 7, off: 8)])
    }

    func testAicFindsVarianceChange() {
        var g = SplitMix64(seed: 11)
        let x = (0..<1000).map { i in g.gaussian() * (i < 637 ? 1 : 6) }
        let k = AicPicker.pick(x)!
        XCTAssertLessThanOrEqual(abs(k - 637), 3)
    }
}
