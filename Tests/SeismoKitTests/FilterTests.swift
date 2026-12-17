import XCTest
@testable import SeismoKit

final class FilterTests: XCTestCase {
    func testBandpassEdgesAreMinus3dB() {
        let f = Butterworth.design(order: 4, band: .bandpass(1, 20), sampleRate: 100)
        XCTAssertEqual(f.sections.count, 4)
        XCTAssertEqual(f.gain(atHz: 1, sampleRate: 100), 1 / 2.0.squareRoot(), accuracy: 1e-9)
        XCTAssertEqual(f.gain(atHz: 20, sampleRate: 100), 1 / 2.0.squareRoot(), accuracy: 1e-9)
        XCTAssertEqual(f.gain(atHz: (1.0 * 20).squareRoot(), sampleRate: 100), 1, accuracy: 1e-3)
        XCTAssertLessThan(f.gain(atHz: 0.1, sampleRate: 100), 1e-3)
        XCTAssertLessThan(f.gain(atHz: 45, sampleRate: 100), 0.05)
    }

    func testLowpassAndHighpassEdges() {
        for order in [2, 3, 4] {
            let lp = Butterworth.design(order: order, band: .lowpass(10), sampleRate: 100)
            let hp = Butterworth.design(order: order, band: .highpass(0.5), sampleRate: 100)
            XCTAssertEqual(lp.gain(atHz: 10, sampleRate: 100), 1 / 2.0.squareRoot(), accuracy: 1e-9)
            XCTAssertEqual(lp.gain(atHz: 0.01, sampleRate: 100), 1, accuracy: 1e-9)
            XCTAssertEqual(hp.gain(atHz: 0.5, sampleRate: 100), 1 / 2.0.squareRoot(), accuracy: 1e-9)
            XCTAssertEqual(hp.gain(atHz: 25, sampleRate: 100), 1, accuracy: 1e-6)
        }
    }

    /// The Swift filter against scipy.signal.butter + sosfilt on the real RJOB recording, sample by sample.
    func testBandpassMatchesScipyOnRealRecording() {
        let fx = RjobFixture.shared
        for (channel, ref) in fx.reference.channels {
            var f = Butterworth.design(order: fx.reference.order,
                                       band: .bandpass(fx.reference.band[0], fx.reference.band[1]),
                                       sampleRate: fx.reference.sampleRate)
            let out = f.run(fx.columns[channel]!)
            XCTAssertLessThan(maxDiff(out, ref.filtered) / maxAbs(ref.filtered), 1e-9, channel)
        }
    }

    func testWoodAndersonDigitalGainMatchesPaperFormula() {
        let wa = WoodAnderson.filter(sampleRate: 100)
        // The bilinear transform squeezes the frequency axis a little: within 0.5% up to 3 Hz (the S waves a phone
        // can feel), 1.6% low at 5 Hz.
        for (f, tolerance) in [(0.2, 0.005), (0.5, 0.005), (1.25, 0.005), (2.0, 0.005), (3.0, 0.005), (5.0, 0.016)] {
            let digital = wa.gain(atHz: f, sampleRate: 100), paper = WoodAnderson.analogGain(atHz: f)
            XCTAssertEqual(digital / paper, 1, accuracy: tolerance, "at \(f) Hz")
        }
        // At the natural period the pre-warped filter is exact.
        XCTAssertEqual(wa.gain(atHz: 1.25, sampleRate: 100) / WoodAnderson.analogGain(atHz: 1.25), 1, accuracy: 1e-12)
    }
}
