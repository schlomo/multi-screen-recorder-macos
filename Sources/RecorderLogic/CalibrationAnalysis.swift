/// Finds a calibration run's flashes in a camera file's pictures and its
/// calibration tones in an audio input's sound, and the delay they agree on (D94).
/// Times are seconds on the recording's shared clock.
public enum CalibrationAnalysis {
    /// A delay needs this many signals agreeing within `agreement`.
    public static let signalsNeeded = 3
    public static let agreement = 1.0 / 30
    /// How far after its aimed time a signal is looked for: the Osmo's microphone comes about 0.56 s late.
    public static let longestDelay = 0.8
    /// How far before its aimed time a signal is looked for.
    public static let earliest = 0.1

    /// The time of each frame whose brightness rose by at least half the series' range, a range of at least
    /// `minimumRange` (0 to 1); a camera that does not see a screen has none.
    public static func flashes(times: [Double], lumas: [Double], minimumRange: Double = 0.04) -> [Double] {
        guard let low = lumas.min(), let high = lumas.max(), high - low >= minimumRange else { return [] }
        return lumas.indices.dropFirst().filter { lumas[$0] - lumas[$0 - 1] >= (high - low) / 2 }.map { times[$0] }
    }

    /// For each aimed time, the onset of the loudest sound shortly after it: the first millisecond above a quarter of the
    /// way from the window's typical level to its peak, when the peak stands out at least `clarity` times.
    public static func tones(
        samples: [Float], start: Double, sampleRate: Double, aimed: [Double], clarity: Float = 8
    ) -> [Double] {
        let block = max(1, Int(sampleRate / 1000))
        return aimed.compactMap { time in
            let first = max(0, Int(((time - earliest - start) * sampleRate).rounded()))
            let end = min(samples.count, Int(((time + longestDelay - start) * sampleRate).rounded()))
            guard end - first >= block * 10 else { return nil }
            let levels = stride(from: first, to: end - block + 1, by: block).map { index in
                samples[index..<index + block].reduce(Float(0)) { max($0, abs($1)) }
            }
            let typical = levels.sorted()[levels.count / 2]
            guard let peak = levels.max(), peak >= clarity * max(typical, 1e-6) else { return nil }
            guard let onset = levels.firstIndex(where: { $0 >= typical + (peak - typical) / 4 }) else { return nil }
            return start + Double(first + onset * block) / sampleRate
        }
    }

    /// The delay the signals agree on: each signal paired with the aimed time it follows within the search window, the
    /// median of the largest group within `agreement` of each other, nil with fewer than `signalsNeeded` in it.
    public static func delay(of signals: [Double], aimed: [Double]) -> Double? {
        let delays = aimed.compactMap { time in
            signals.map { $0 - time }.filter { $0 >= -earliest && $0 <= longestDelay }.min()
        }.sorted()
        let groups = delays.map { center in delays.filter { abs($0 - center) <= agreement / 2 } }
        guard let group = groups.max(by: { $0.count < $1.count }), group.count >= signalsNeeded else { return nil }
        return group[group.count / 2]
    }
}
