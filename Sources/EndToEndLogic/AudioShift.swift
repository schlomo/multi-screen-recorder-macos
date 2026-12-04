/// Whether the VM's audio shifted during a calibration run or a recording: each calibration tone or click the system audio carries should
/// start at its aimed time plus the tap offset, as the tap and the system audio stamp alike (+21.1 to +21.4 ms
/// against +21.2 to +21.5 ms, 2026-12-04); under load both moved by 32 and 61 ms mid-run, and the audio input
/// delay's truth with them. `rigMoved` says whether the rig's own evidence (the relay's stamps, the tap offset after)
/// shows it too, which is when a shifted tone or click is the rig's and not the recorder's.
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

    /// Whether the relay's largest slip (`AudioRelayLine.largestSlip`) may have moved its copies beyond `limit`.
    public static func slipTooLarge(_ largest: Double) -> Bool { largest > limit }

    /// Whether the rig itself shows that the VM's audio moved in the run, as only the recorder's own system audio file
    /// shows a tone shifted: the relay's stamps slipped beyond `limit`, or the tap offset the marks measured after the run
    /// differs from the one before by more than `limit`, or went unheard. A shift without it may be the
    /// recorder's fault, so the value is judged.
    public static func rigMoved(slipLargest: Double, tapOffset: Double, tapOffsetAfter: Double?) -> Bool {
        slipTooLarge(slipLargest) || tapOffsetMoved(tapOffset, after: tapOffsetAfter)
    }

    /// Whether the tap offset after a run differs from the one before by more than `limit`, or went unheard.
    public static func tapOffsetMoved(_ before: Double, after: Double?) -> Bool {
        after.map { abs($0 - before) > limit } ?? true
    }

    /// Whether the system audio file shows the calibration tones: more than half of the `aimed` ones have their onset
    /// within reach of their place (`matches`); false without tones to look for or without such a file (`onsets` nil).
    /// A relay that copied no sound is then the rig's, `msr calibrate` having played them and the tap missed them.
    public static func tonesShown(aimed: [Double], onsets: [Double]?, tapOffset: Double, from start: Double) -> Bool {
        guard let onsets, !aimed.isEmpty else { return false }
        return matches(aimed: aimed, onsets: onsets, tapOffset: tapOffset, from: start).count * 2 > aimed.count
    }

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

    /// For each aimed tone whose place (its aimed time plus `tapOffset`) is at or after `start`, the system audio
    /// file's first sample, its first onset from `reachBefore` before its place to `reachAfter` after: the relay's
    /// copy of a tone placed before the file must not count as that tone.
    public static func heard(aimed: [Double], onsets: [Double], tapOffset: Double, from start: Double) -> [Double] {
        matches(aimed: aimed, onsets: onsets, tapOffset: tapOffset, from: start).map(\.onset)
    }

    /// Each tone `heard` less its place.
    public static func shifts(aimed: [Double], onsets: [Double], tapOffset: Double, from start: Double) -> [Double] {
        matches(aimed: aimed, onsets: onsets, tapOffset: tapOffset, from: start).map { $0.onset - $0.place }
    }

    private static func matches(aimed: [Double], onsets: [Double], tapOffset: Double,
                                from start: Double) -> [(place: Double, onset: Double)] {
        aimed.map { $0 + tapOffset }.filter { $0 >= start }.compactMap { place in
            onsets.first { $0 >= place - reachBefore && $0 <= place + reachAfter }.map { (place, $0) }
        }
    }

    /// The largest shift beyond `limit`; nil when every tone kept its place.
    public static func shifted(_ shifts: [Double]) -> Double? {
        shifts.max { abs($0) < abs($1) }.flatMap { abs($0) > limit ? $0 : nil }
    }

    /// The largest shift beyond `limit` from the median of `shifts`: for a file placed by its timecode, whose place
    /// against times of day is off by up to a frame, all its tones alike.
    public static func movedApart(_ shifts: [Double]) -> Double? {
        guard !shifts.isEmpty else { return nil }
        let median = shifts.sorted()[shifts.count / 2]
        return shifted(shifts.map { $0 - median })
    }
}
