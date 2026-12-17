import SwiftUI

struct ContentView: View {
    let model: SeismoModel

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                if model.sensorMissing {
                    Text("This device has no motion sensor (the iOS Simulator has none). Run PocketSeismo on an iPhone.")
                        .foregroundStyle(.orange)
                }
                Text("Lay the phone flat on a table that stands on the floor, away from footsteps.")
                    .font(.callout).foregroundStyle(.secondary)
                TraceView(values: model.recentUp)
                    .frame(height: 160)
                    .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                HStack {
                    Text("STA/LTA").foregroundStyle(.secondary)
                    ProgressView(value: min(model.ratio, 8), total: 8).tint(model.triggered ? .red : .yellow)
                    Text(String(format: "%.1f", model.ratio)).monospacedDigit()
                }
                Text(model.triggered ? "Shaking detected: recording" : "Listening")
                    .font(.headline).foregroundStyle(model.triggered ? .red : .primary)
                List(model.detections) { d in
                    VStack(alignment: .leading) {
                        Text(d.date, style: .time).font(.headline)
                        if let m = d.magnitude, let r = d.distanceKm {
                            Text(String(format: "Magnitude about %.1f, about %.0f km away", m, r))
                        } else {
                            Text("Shaking without a clear S wave: no magnitude")
                        }
                        Text(String(format: "Peak horizontal acceleration %.3f m/s²", d.peakAcceleration))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .listStyle(.plain)
            }
            .padding()
            .navigationTitle("PocketSeismo")
        }
    }
}

/// The last 20 s of the band-passed vertical shaking.
struct TraceView: View {
    let values: [Double]

    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let peak = max(values.map(abs).max() ?? 0, 0.01)
            var path = Path()
            for (i, v) in values.enumerated() {
                let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                let y = size.height / 2 - CGFloat(v / peak) * size.height * 0.45
                if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(path, with: .color(.cyan), lineWidth: 1)
        }
    }
}
