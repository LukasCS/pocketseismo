import Foundation

/// The Akaike information criterion onset picker (Maeda 1985): the onset is where splitting the window into a
/// "before" and an "after" part explains the change in variance best,
/// AIC(k) = k log(var(x[0...k])) + (N - k - 1) log(var(x[k+1..<N])).
public enum AicPicker {
    /// Returns the index of the AIC minimum within x, or nil when the window is too short.
    public static func pick(_ x: [Double]) -> Int? { pick(channels: [x]) }

    /// The same for several axes recorded together: the variance is the sum of the axes' variances.
    public static func pick(channels: [[Double]]) -> Int? {
        guard let n = channels.first?.count, n >= 8, channels.allSatisfy({ $0.count == n }) else { return nil }
        var s1 = [[Double]](repeating: [Double](repeating: 0, count: n + 1), count: channels.count), s2 = s1
        for (c, x) in channels.enumerated() {
            for i in 0..<n { s1[c][i + 1] = s1[c][i] + x[i]; s2[c][i + 1] = s2[c][i] + x[i] * x[i] }
        }
        func variance(_ a: Int, _ b: Int) -> Double { // samples a..<b, summed over the axes
            let m = Double(b - a)
            var v = 0.0
            for c in channels.indices {
                let mean = (s1[c][b] - s1[c][a]) / m
                v += (s2[c][b] - s2[c][a]) / m - mean * mean
            }
            return max(v, 1e-300)
        }
        var best: (Int, Double)? = nil
        for k in 2..<(n - 3) {
            let aic = Double(k) * log(variance(0, k + 1)) + Double(n - k - 1) * log(variance(k + 1, n))
            if best == nil || aic < best!.1 { best = (k, aic) }
        }
        return best.map { $0.0 + 1 }
    }
}
