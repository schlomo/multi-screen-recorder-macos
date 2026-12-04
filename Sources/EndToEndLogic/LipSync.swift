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

/// Lip sync, judged without the recorder's files (docs/design/end-to-end-tests.md, "The flash helper"): the
/// recording's offset of a flash in the test camera's file against its click in the loopback device's file must be
/// within one frame of the physical one, when macOS presented the flash less when the sound was played.
public enum LipSync {
    /// The median over the flashes of each presented time less the click it was flashed at, as played (the latest
    /// whole second of the tone at or before it); nil without flashes. No tap offset: the microphone's calibrated value
    /// takes it out, so the loopback device's clicks land at the played time.
    public static func physicalOffset(presented: [Double], toneStart: Double) -> Double? {
        let offsets = presented.map { time in time - (toneStart + (time - toneStart).rounded(.down)) }.sorted()
        return offsets.isEmpty ? nil : offsets[offsets.count / 2]
    }

    public static func holds(recordingOffset: Double, physicalOffset: Double) -> Bool {
        abs(recordingOffset - physicalOffset) <= EndToEndValues.cameraCalibrationTolerance
    }
}
