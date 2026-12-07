/// The flash helper's standard output (`msr-end-to-end flash`): a line `tone <seconds>`, the host time its tone's
/// first sample played, and a line `flash <seconds> <source>` for each flash, the host time its first frame went out:
/// `presented`, macOS's record of it, or `display-link`, the frame's target time where macOS reported none.
public struct FlashHelperOutput: Sendable, Equatable {
    public var toneStart: Double?
    public var flashes: [Double] = []
    public var sources: [String] = []

    public init(text: String) {
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: " ")
            guard fields.count >= 2, let value = Double(fields[1]) else { continue }
            switch fields[0] {
            case "tone": toneStart = value
            case "flash" where fields.count == 3:
                flashes.append(value)
                sources.append(String(fields[2]))
            default: break
            }
        }
    }
}

/// Lip sync, reported, not judged (docs/design/vm-test-devices.md): the recording's offset of a flash in the test
/// camera's file against its click in the loopback device's file beside the physical one, when the feed first saw the
/// flash less when the sound was played. Each file is judged on its own against the rig's records instead.
public enum LipSync {
    /// The median over the flashes of each as the test camera's input first saw it (the feed's first screenshot showing
    /// it) less the click it was flashed at, as played (the latest whole second of the tone at or before it); nil
    /// without flashes. No tap offset: the microphone's calibrated value takes it out, so the loopback device's clicks
    /// land at the played time.
    public static func physicalOffset(seen: [Double], toneStart: Double) -> Double? {
        let offsets = seen.map { time in time - (toneStart + (time - toneStart).rounded(.down)) }.sorted()
        return offsets.isEmpty ? nil : offsets[offsets.count / 2]
    }
}

/// When the test camera's feed takes its screenshots: one per feed frame (`next`).
public enum ScreenshotPace {
    /// Where the test camera's feed aims its next screenshot's stamp, at or after `now` (host clock): one per feed
    /// frame, half a frame (`interval`) before the screen time that frame shows. Feed frames lie on whole multiples of
    /// `interval` and each shows the screen `feedDelay` earlier, so a screenshot stamped up to half a frame off its aim
    /// still belongs to its own feed frame: a flash reaches the camera the feed delay plus half a frame to one and a
    /// half frames after the screen showed it, a spread of one frame, as a real camera's.
    public static func next(atOrAfter now: Double, feedDelay: Double, interval: Double) -> Double {
        let phase = -feedDelay - interval / 2
        return ((now - phase) / interval).rounded(.up) * interval + phase
    }

    /// When the feed asks for its next screenshot (`at`) and the stamp it aims at (`aim`): the next feed frame's aim
    /// (`next`) not yet taken (at least half a frame past the last, `aimed`), asked for `lead` early, never before
    /// `now`.
    public static func ask(now: Double, aimed: Double, lead: Double, feedDelay: Double, interval: Double) -> (aim: Double, at: Double) {
        let aim = next(atOrAfter: max(now + lead, aimed + interval / 2), feedDelay: feedDelay, interval: interval)
        return (aim, aim - lead)
    }

    /// How much earlier than its aim the feed asks for a screenshot: the median of how long the recent stamps came after
    /// their asking (`late`), within a frame either way, so the stamps land on their aims; 0 before any.
    public static func lead(late: [Double], interval: Double) -> Double {
        guard !late.isEmpty else { return 0 }
        return min(max(late.sorted()[late.count / 2], -interval), interval)
    }

    /// For the run log: how many screenshots were taken, how many a second, the longest gap between two, and how many
    /// feed frames showed no new one (each feed frame should show its own).
    public static func rate(times: [Double], feedFramesWithoutNew: Int, feedFrames: Int) -> String {
        let shown = String(format: "%d of %d feed frames showed no new one", feedFramesWithoutNew, feedFrames)
        guard let first = times.first, let last = times.last, last > first else { return "\(times.count) screen frames, \(shown)" }
        let longest = zip(times, times.dropFirst()).map { $1 - $0 }.max() ?? 0
        return String(format: "%d screen frames, %.1f a second, at most %.0f ms apart, %@", times.count,
                      Double(times.count - 1) / (last - first), longest * 1000, shown)
    }
}
