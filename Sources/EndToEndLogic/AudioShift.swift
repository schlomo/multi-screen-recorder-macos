/// Whether the VM's audio shifted during a calibration run: each calibration tone the system audio carries should
/// start at its aimed time plus the tap offset, as the tap and the system audio stamp alike (+21.1 to +21.4 ms
/// against +21.2 to +21.5 ms, 2026-12-04); under load both moved by 32 and 61 ms mid-run, and the audio input
/// delay's truth with them.
public enum AudioShift {
    /// The loudness a tone's start reaches, and how long before it the system audio stays below it.
    static let threshold: Float = 0.05
    static let quiet = 0.15
    /// How far before and after where it should start a tone is looked for: after up to 0.8 s, short of the next
    /// tone (1.2 s or more apart), as the system audio may lose the original and carry only the relay's copy.
    static let reachBefore = 0.1
    static let reachAfter = 0.8
    /// The most a tone may move: half a frame, as the audio input delay's tolerance.
    public static let limit = 1.0 / 60

    /// Where each sound starts, in seconds from `startsAt`: a sample at `threshold` or above after `quiet` below it.
    public static func onsets(samples: [Float], sampleRate: Double, startsAt: Double) -> [Double] {
        var found: [Double] = [], last = -Double.infinity
        for (index, sample) in samples.enumerated() where abs(sample) >= threshold {
            let time = Double(index) / sampleRate
            if time - last > quiet { found.append(startsAt + time) }
            last = time
        }
        return found
    }

    /// For each aimed tone heard, its first onset from `reachBefore` before the aimed time plus `tapOffset` to
    /// `reachAfter` after, less that.
    public static func shifts(aimed: [Double], onsets: [Double], tapOffset: Double) -> [Double] {
        aimed.compactMap { time in
            let expected = time + tapOffset
            return onsets.first { $0 >= expected - reachBefore && $0 <= expected + reachAfter }.map { $0 - expected }
        }
    }

    /// The largest shift beyond `limit`; nil when every tone kept its place.
    public static func shifted(_ shifts: [Double]) -> Double? {
        shifts.max { abs($0) < abs($1) }.flatMap { abs($0) > limit ? $0 : nil }
    }
}
