import Foundation
@testable import SeismoKit

/// The real recording from station RJOB (ObsPy's example data) and ObsPy's results on it.
struct RjobFixture {
    struct Channel: Decodable {
        let filtered: [Double]
        let ratio: [Double]
        let events: [[Int]]
    }
    struct Reference: Decodable {
        let sampleRate: Double
        let band: [Double]
        let order: Int
        let nsta: Int
        let nlta: Int
        let on: Double
        let off: Double
        let channels: [String: Channel]
    }

    let columns: [String: [Double]]
    let reference: Reference

    static let shared: RjobFixture = load()

    private static func load() -> RjobFixture {
        let dir = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!
        let csv = try! String(contentsOf: dir.appendingPathComponent("rjob.csv"), encoding: .utf8)
        var lines = csv.split(separator: "\n")
        let names = lines.removeFirst().split(separator: ",").map(String.init)
        var cols = [String: [Double]]()
        for name in names { cols[name] = [] }
        for line in lines {
            for (name, cell) in zip(names, line.split(separator: ",")) { cols[name]!.append(Double(cell)!) }
        }
        let data = try! Data(contentsOf: dir.appendingPathComponent("rjob-obspy.json"))
        return RjobFixture(columns: cols, reference: try! JSONDecoder().decode(Reference.self, from: data))
    }
}

func maxAbs(_ x: [Double]) -> Double { x.reduce(0) { max($0, abs($1)) } }
func maxDiff(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).reduce(0) { max($0, abs($1.0 - $1.1)) } }
