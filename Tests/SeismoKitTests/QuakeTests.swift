import XCTest
@testable import SeismoKit

final class QuakeTests: XCTestCase {
    func testMagnitudeFormulaRoundTrip() {
        for m in [2.0, 4.5, 6.0] {
            for r in [10.0, 100.0, 500.0] {
                XCTAssertEqual(LocalMagnitude.ml(amplitudeNm: LocalMagnitude.amplitudeNm(ml: m, distanceKm: r), distanceKm: r), m, accuracy: 1e-12)
            }
        }
        // IASPEI 2013: at 100 km, ML 3 is a Wood-Anderson amplitude of 1 mm with the old magnification of 2080.
        XCTAssertEqual(LocalMagnitude.ml(amplitudeNm: 1e6 / 2080, distanceKm: 100), 3.0, accuracy: 0.01)
        XCTAssertEqual(LocalMagnitude.distanceKm(sMinusP: 10), 84, accuracy: 1e-9)
    }

    func testOneSimulatedQuake() {
        let q = SimulatedQuake(magnitude: 5.0, distanceKm: 40, seed: 42)
        let r = QuakeAnalyzer.analyze(q.recording())
        XCTAssertEqual(r.events.count, 1)
        let p = Double(r.pIndex!) / q.sampleRate, s = Double(r.sIndex!) / q.sampleRate
        XCTAssertEqual(p, q.pArrivalSeconds, accuracy: 0.2)
        XCTAssertEqual(s, q.sArrivalSeconds, accuracy: 0.4)
        XCTAssertEqual(r.distanceKm!, 40, accuracy: 3)
        XCTAssertEqual(r.magnitude!, 5.0, accuracy: 0.1)
    }

    func testNoiseAloneTriggersNothing() {
        var q = SimulatedQuake(magnitude: 5, distanceKm: 40, seed: 7)
        q.magnitude = -10 // no quake: only noise and gravity
        let r = QuakeAnalyzer.analyze(q.recording())
        XCTAssertEqual(r.events.count, 0)
        XCTAssertNil(r.magnitude)
    }

    /// 50 random quakes, magnitude 4 to 6 and 10 to 120 km away: every one strong enough to stand out from the
    /// sensor noise is detected, and its magnitude comes back within 0.2.
    func testRandomQuakes() {
        var detected = 0
        for seed in UInt64(1)...50 {
            let q = SimulatedQuake.random(seed: seed)
            let aS = q.sAmplitude
            let r = QuakeAnalyzer.analyze(q.recording(aS: aS))
            let strong = 0.3 * aS >= 5 * q.noiseRms // P wave at least 5 times the noise
            if strong { XCTAssertFalse(r.events.isEmpty, "seed \(seed) M\(q.magnitude) R\(q.distanceKm)") }
            if let m = r.magnitude, !r.events.isEmpty {
                detected += 1
                XCTAssertEqual(m, q.magnitude, accuracy: 0.2, "seed \(seed)")
            }
        }
        XCTAssertGreaterThan(detected, 10)
    }

    func testRealRecordingPick() {
        let fx = RjobFixture.shared
        let rec = Recording(sampleRate: 100, up: fx.columns["EHZ"]!, north: fx.columns["EHN"]!, east: fx.columns["EHE"]!)
        var s = DetectorSettings()
        s.longWindowSeconds = 5
        s.triggerOn = 3
        let r = QuakeAnalyzer.analyze(rec, settings: s)
        XCTAssertEqual(r.events.first?.on, 499)
        let p = r.pIndex!
        XCTAssertTrue((450...499).contains(p), "P pick \(p)")
    }
}
