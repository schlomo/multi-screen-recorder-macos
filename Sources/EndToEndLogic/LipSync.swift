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

/// Lip sync, judged without the recorder's files (docs/design/vm-test-devices.md): the
/// recording's offset of a flash in the test camera's file against its click in the loopback device's file must be
/// within one frame of the physical one, when macOS presented the flash less when the sound was played.
public enum LipSync {
    /// The median over the flashes of each as the test camera's input first saw it (the feed's first screenshot showing
    /// it) less the click it was flashed at, as played (the latest whole second of the tone at or before it); nil
    /// without flashes. No tap offset: the microphone's calibrated value takes it out, so the loopback device's clicks
    /// land at the played time.
    public static func physicalOffset(seen: [Double], toneStart: Double) -> Double? {
        let offsets = seen.map { time in time - (toneStart + (time - toneStart).rounded(.down)) }.sorted()
        return offsets.isEmpty ? nil : offsets[offsets.count / 2]
    }

    /// Within one frame, the recording's tolerance, and the screenshots' `spacing`: a flash is first seen up to that late.
    public static func holds(recordingOffset: Double, physicalOffset: Double, spacing: Double) -> Bool {
        abs(recordingOffset - physicalOffset) <= EndToEndValues.cameraCalibrationTolerance + spacing
    }
}

/// When the test camera's feed takes its screenshots: back to back around each click the flash helper flashes at, so a
/// flash's first sight is precise, and `ScreenFeed.interval` apart elsewhere, as back to back starves the VM's audio.
public enum ScreenshotPace {
    public static func isDense(at time: Double, clicks: [Double]) -> Bool {
        clicks.contains { time >= $0 - EndToEndValues.lipSyncDenseBefore && time <= $0 + EndToEndValues.lipSyncDenseAfter }
    }

    /// The largest gap between screenshots next to each other both taken back to back: how late a flash there may
    /// be first seen; nil when none were.
    public static func spacing(times: [Double], clicks: [Double]) -> Double? {
        zip(times, times.dropFirst()).filter { isDense(at: $0.0, clicks: clicks) && isDense(at: $0.1, clicks: clicks) }
            .map { $0.1 - $0.0 }.max()
    }
}
