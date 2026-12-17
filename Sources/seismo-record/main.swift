import Foundation
import SeismoKit

// seismo-record: runs SeismoKit and writes what it found as JSON.
//
//   seismo-record measure [COUNT]          magnitude, distance and arrival-time errors over COUNT random
//                                          simulated quakes (default 200), as one JSON object
//   seismo-record rjob RJOB.csv            band-pass output, STA/LTA and triggers on each axis of the real RJOB
//                                          recording (1-20 Hz, order 4, 0.5 s / 5 s, on 3, off 1.5), as JSON
//   seismo-record replay OUT.json RJOB.csv the recording the web page plays back: the real RJOB recording and
//                                          three simulated quakes, with every series the page draws

func round4(_ x: Double) -> Double { (x * 1e4).rounded() / 1e4 }

func measure(count: Int) -> [String: Any] {
    var detected = 0, strongMissed = 0, falseMagnitudes = 0
    var magErr: [Double] = [], pErr: [Double] = [], sErr: [Double] = [], distErr: [Double] = []
    for seed in UInt64(1)...UInt64(count) {
        let q = SimulatedQuake.random(seed: seed)
        let aS = q.sAmplitude
        let r = QuakeAnalyzer.analyze(q.recording(aS: aS))
        let strong = 0.3 * aS >= 5 * q.noiseRms
        if r.events.isEmpty { if strong { strongMissed += 1 }; continue }
        detected += 1
        guard let p = r.pIndex, let s = r.sIndex, let d = r.distanceKm, let m = r.magnitude else { falseMagnitudes += 1; continue }
        pErr.append(Double(p) / q.sampleRate - q.pArrivalSeconds)
        sErr.append(Double(s) / q.sampleRate - q.sArrivalSeconds)
        distErr.append(d - q.distanceKm)
        magErr.append(m - q.magnitude)
    }
    func stats(_ x: [Double]) -> [String: Double] {
        guard !x.isEmpty else { return [:] }
        let mean = x.reduce(0, +) / Double(x.count)
        return ["mean": round4(mean), "worstAbs": round4(x.map(abs).max()!),
                "meanAbs": round4(x.map(abs).reduce(0, +) / Double(x.count))]
    }
    return ["quakes": count, "detected": detected, "strongButMissed": strongMissed,
            "detectedWithoutMagnitude": falseMagnitudes, "magnitudeError": stats(magErr),
            "pArrivalErrorSeconds": stats(pErr), "sArrivalErrorSeconds": stats(sErr), "distanceErrorKm": stats(distErr)]
}

func series(_ x: [Double], step: Int = 1) -> [Double] { stride(from: 0, to: x.count, by: step).map { round4(x[$0]) } }

func scenario(name: String, note: String, rec: Recording, settings: DetectorSettings, truth: SimulatedQuake?,
              measuresMagnitude: Bool = true) -> [String: Any] {
    let r = QuakeAnalyzer.analyze(rec, settings: settings)
    let fs = rec.sampleRate
    // The traces the page draws: each axis through the detector's band-pass (1 to 20 Hz), as the trigger sees it.
    func band(_ x: [Double]) -> [Double] {
        var f = Butterworth.design(order: settings.filterOrder, band: .bandpass(settings.bandLowHz, settings.bandHighHz), sampleRate: fs)
        // Start from zero so a constant offset (gravity on the vertical axis) does not make a jump at the start.
        return series(f.run(x.map { $0 - x[0] }))
    }
    var out: [String: Any] = [
        "name": name, "note": note, "sampleRate": fs, "count": rec.count,
        "up": band(rec.up), "north": band(rec.north), "east": band(rec.east),
        "ratio": r.ratio.map { round4($0) },
        "triggerOn": settings.triggerOn, "triggerOff": settings.triggerOff,
        "events": r.events.map { [$0.on, $0.off] },
        "peakAcceleration": round4(r.peakAcceleration),
    ]
    if let p = r.pIndex { out["pIndex"] = p }
    guard measuresMagnitude else { return out }
    if let s = r.sIndex { out["sIndex"] = s }
    if let d = r.distanceKm { out["distanceKm"] = round4(d) }
    if let a = r.woodAndersonNm { out["woodAndersonNm"] = round4(a) }
    if let m = r.magnitude { out["magnitude"] = round4(m) }
    if let q = truth {
        out["truth"] = ["magnitude": round4(q.magnitude), "distanceKm": round4(q.distanceKm),
                        "pArrivalSeconds": q.pArrivalSeconds, "sArrivalSeconds": round4(q.sArrivalSeconds)]
    }
    return out
}

func readCsv(_ path: String) -> [String: [Double]] {
    let text = try! String(contentsOfFile: path, encoding: .utf8)
    var lines = text.split(separator: "\n")
    let names = lines.removeFirst().split(separator: ",").map(String.init)
    var cols = [String: [Double]]()
    for n in names { cols[n] = [] }
    for line in lines { for (n, c) in zip(names, line.split(separator: ",")) { cols[n]!.append(Double(c)!) } }
    return cols
}

func json(_ object: Any) -> String {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    return String(decoding: data, as: UTF8.self)
}

let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "" {
case "measure":
    print(json(measure(count: args.count > 2 ? Int(args[2])! : 200)))
case "rjob":
    guard args.count > 2 else { FileHandle.standardError.write(Data("usage: seismo-record rjob RJOB.csv\n".utf8)); exit(2) }
    var out: [String: Any] = [:]
    for (name, x) in readCsv(args[2]) {
        var f = Butterworth.design(order: 4, band: .bandpass(1, 20), sampleRate: 100)
        let filtered = f.run(x)
        let ratio = StaLta.classic(filtered, shortWindow: 50, longWindow: 500)
        out[name] = ["filtered": filtered, "ratio": ratio,
                     "events": Trigger.events(ratio, on: 3, off: 1.5).map { [$0.on, $0.off] }]
    }
    print(json(out))
case "replay":
    guard args.count > 3 else { FileHandle.standardError.write(Data("usage: seismo-record replay OUT.json RJOB.csv\n".utf8)); exit(2) }
    let cols = readCsv(args[3])
    var rjobSettings = DetectorSettings()
    rjobSettings.longWindowSeconds = 5 // the recording is only 30 s long
    rjobSettings.triggerOn = 3
    var scenarios: [[String: Any]] = [scenario(
        name: "Real recording: station RJOB, Bavaria, 2009-08-24 00:20:03 UTC",
        note: "Counts from a velocity seismometer (ObsPy example data), not a phone. The trigger and the P arrival are real; no magnitude, because the distance is not known from this recording alone.",
        rec: Recording(sampleRate: 100, up: cols["EHZ"]!, north: cols["EHN"]!, east: cols["EHE"]!),
        settings: rjobSettings, truth: nil, measuresMagnitude: false)]
    for (m, d, seed) in [(5.0, 40.0, UInt64(42)), (4.6, 18.0, UInt64(7)), (5.8, 95.0, UInt64(19))] {
        let q = SimulatedQuake(magnitude: m, distanceKm: d, sFrequencyHz: 2.2, pFrequencyHz: 6.5, azimuthDegrees: 35, seed: seed)
        scenarios.append(scenario(
            name: String(format: "Simulated: magnitude %.1f, %.0f km away", m, d),
            note: "Simulated phone on a table: acceleration in m/s^2 with sensor noise of 0.003 m/s^2. The true values are shown next to what the Swift code found.",
            rec: q.recording(), settings: DetectorSettings(), truth: q))
    }
    let swiftVersion = ProcessInfo.processInfo.environment["SWIFT_VERSION_TEXT"] ?? "unknown"
    #if os(Linux)
    let platform = "Linux"
    #else
    let platform = "macOS"
    #endif
    let iso = ISO8601DateFormatter()
    let doc: [String: Any] = ["recordedAt": iso.string(from: Date()), "platform": platform, "swift": swiftVersion,
                              "measure": measure(count: 500), "scenarios": scenarios]
    try! json(doc).write(toFile: args[2], atomically: true, encoding: .utf8)
    print("wrote \(args[2])")
default:
    FileHandle.standardError.write(Data("usage: seismo-record measure [COUNT] | rjob RJOB.csv | replay OUT.json RJOB.csv\n".utf8))
    exit(2)
}
