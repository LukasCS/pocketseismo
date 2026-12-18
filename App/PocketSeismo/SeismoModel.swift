import Foundation
import Observation
import SeismoKit

/// Keeps the last 60 s of shaking, runs the live STA/LTA trigger on every sample, and when an event ends runs the
/// full analysis (P and S picks, distance, magnitude) from SeismoKit on the buffered minute.
@Observable
final class SeismoModel {
    struct Detection: Identifiable {
        let id = UUID()
        let date: Date
        let magnitude: Double?
        let distanceKm: Double?
        let peakAcceleration: Double
    }

    private(set) var ratio = 0.0
    private(set) var triggered = false
    private(set) var detections: [Detection] = []
    private(set) var recentUp: [Double] = []      // last 20 s of band-passed vertical shaking, for the chart
    private(set) var sensorMissing = false

    private let settings = DetectorSettings()
    private let fs = MotionSource.sampleRate
    private let source = MotionSource()
    private var band: SectionFilter
    private var stalta: StaLta.Stream
    private var up: [Double] = []
    private var north: [Double] = []
    private var east: [Double] = []
    private var sinceTrigger = 0

    init() {
        band = Butterworth.design(order: settings.filterOrder,
                                  band: .bandpass(settings.bandLowHz, settings.bandHighHz), sampleRate: fs)
        stalta = StaLta.Stream(shortWindow: Int(settings.shortWindowSeconds * fs),
                               longWindow: Int(settings.longWindowSeconds * fs))
    }

    func start() {
        sensorMissing = !source.isAvailable
        source.start { [weak self] u, n, e in self?.add(u, n, e) }
    }

    func stop() { source.stop() }

    private func add(_ u: Double, _ n: Double, _ e: Double) {
        let keep = Int(60 * fs)
        up.append(u); north.append(n); east.append(e)
        if up.count > keep { up.removeFirst(up.count - keep); north.removeFirst(north.count - keep); east.removeFirst(east.count - keep) }
        let filtered = band.step(u)
        let r = stalta.step(filtered)
        var startAnalysis = false
        if !triggered, r > settings.triggerOn { triggered = true; sinceTrigger = 0 }
        else if triggered {
            sinceTrigger += 1
            if r <= settings.triggerOff { triggered = false; startAnalysis = true }
        }
        let snapshot = startAnalysis ? Recording(sampleRate: fs, up: up, north: north, east: east) : nil
        DispatchQueue.main.async {
            self.ratio = r
            self.recentUp.append(filtered)
            if self.recentUp.count > Int(20 * self.fs) { self.recentUp.removeFirst() }
        }
        if let rec = snapshot {
            DispatchQueue.global(qos: .userInitiated).async {
                let report = QuakeAnalyzer.analyze(rec, settings: self.settings)
                DispatchQueue.main.async {
                    self.detections.insert(Detection(date: Date(), magnitude: report.magnitude,
                                                     distanceKm: report.distanceKm,
                                                     peakAcceleration: report.peakAcceleration), at: 0)
                }
            }
        }
    }
}
