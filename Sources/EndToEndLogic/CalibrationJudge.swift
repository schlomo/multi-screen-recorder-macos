import Foundation

/// What a calibration run saved for a source, against its true value (docs/design/end-to-end-tests.md, "The
/// calibration scenarios"): right within the tolerance, refused when it saved no value, wrong otherwise. A wrong value
/// fails the scenario; a refusal does not.
public enum CalibrationVerdict: String, Sendable, CaseIterable {
    case right, refused, wrong
}

public enum CalibrationJudge {
    public struct Judged: Sendable, Equatable {
        public var verdict: CalibrationVerdict
        public var measured: Double?
    }

    /// The test camera's picture delay in the calibration file: within one frame of `truth` (picture against
    /// picture) plus half the feed's frame interval, the half frame the saved value carries (calibration.md).
    public static func camera(_ calibration: JSONValue?, uniqueID: String, truth: Double) -> Judged {
        let entry = calibration?["cameras"]?.array?.first { $0["uniqueID"]?.string == uniqueID }
        return judge(entry?["pictureDelay"]?.number, truth: truth + halfFeedFrame, within: EndToEndValues.cameraCalibrationTolerance)
    }

    /// Half the test camera's frame interval.
    public static let halfFeedFrame = 0.5 / Double(TestCameraProtocol.framesPerSecond)

    /// A microphone's audio input delay in the calibration file: within half a frame of `truth`; an entry the run
    /// heard nothing from has none.
    public static func microphone(_ calibration: JSONValue?, uid: String, truth: Double) -> Judged {
        let entry = calibration?["microphones"]?.array?.first { $0["uid"]?.string == uid }
        return judge(entry?["audioInputDelay"]?.number, truth: truth, within: EndToEndValues.microphoneCalibrationTolerance)
    }

    static func judge(_ measured: Double?, truth: Double, within tolerance: Double) -> Judged {
        guard let measured else { return Judged(verdict: .refused, measured: nil) }
        return Judged(verdict: abs(measured - truth) <= tolerance ? .right : .wrong, measured: measured)
    }
}

/// The verdicts of a scenario's calibration runs, counted per effect, for the run log.
public struct CalibrationTally: Sendable, Equatable {
    public private(set) var counts: [String: [CalibrationVerdict: Int]] = [:]

    public init() {}

    public mutating func add(_ effect: String, _ verdict: CalibrationVerdict) { counts[effect, default: [:]][verdict, default: 0] += 1 }

    /// "camera exposure-dip: 1 right, 0 refused, 1 wrong", one per effect, sorted.
    public var lines: [String] {
        counts.keys.sorted().map { effect in
            "\(effect): " + CalibrationVerdict.allCases.map { "\(counts[effect]?[$0] ?? 0) \($0.rawValue)" }.joined(separator: ", ")
        }
    }
}

/// The flashes in a video file: the frames whose brightness rises through the middle between the file's darkest and
/// brightest frame.
public enum FlashOnsets {
    public static func onsets(brightness: [Double], times: [Double]) -> [Double] {
        risingFrames(brightness: brightness).map { times[$0] }
    }

    /// A camera's flashes on its frames' capture times: each halfway between the capture of the frame before the rise
    /// and the frame risen, as the flash came between them.
    public static func betweenFrames(brightness: [Double], times: [Double]) -> [Double] {
        risingFrames(brightness: brightness).map { PictureDelayTruth.between(times, before: $0) }
    }

    /// The frames whose brightness rises through the middle, but for a rise lit longer than `flashLongestLit`, counted in
    /// the file's frames, one per tick (capture times would read a still screen's held frame as not lit at all).
    static func risingFrames(brightness: [Double]) -> [Int] {
        guard let low = brightness.min(), let high = brightness.max(), high - low >= EndToEndValues.flashSeenRise else { return [] }
        let middle = (low + high) / 2
        let longestLitFrames = Int((EndToEndValues.flashLongestLit * Double(TestCameraProtocol.framesPerSecond)).rounded())
        return zip(brightness, brightness.dropFirst()).enumerated().compactMap { index, pair in
            guard pair.0 < middle && pair.1 >= middle else { return nil }
            let rise = index + 1
            let lit = brightness[rise...].prefix { $0 >= middle }.count
            return lit > longestLitFrames ? nil : rise
        }
    }
}

/// The test camera's true picture delay, picture against picture: when its file first shows each flash, less when the
/// screen file showed it, both on the recording's time; the feed's own delay leaves out its capture's lag.
public enum PictureDelayTruth {
    /// How long after a screen file's flash a camera's may come to be taken for it.
    static let longest = 0.8

    /// The median over the camera's flashes of each less the latest screen flash at most `longest` before it; nil
    /// when fewer than half of them have one.
    public static func delay(cameraFlashes: [Double], screenFlashes: [Double]) -> Double? {
        let delays = cameraFlashes.compactMap { camera in
            screenFlashes.last { $0 <= camera && camera - $0 <= longest }.map { camera - $0 }
        }.sorted()
        guard !delays.isEmpty, delays.count * 2 >= cameraFlashes.count else { return nil }
        return delays[delays.count / 2]
    }

    /// The screen file's lag behind the flashes the feed saw in its own screenshots, which no recorder code times: the
    /// median over the seen flashes within `span` (the file's first to last frame time) of the nearest screen flash
    /// within `nearest`, less the seen one; nil when fewer than half have one. A screenshot may come up to a frame late, so it
    /// may be negative.
    public static func screenFileLag(screenFlashes: [Double], seen: [Double], within span: ClosedRange<Double>) -> Double? {
        let seen = seen.filter(span.contains)
        let lags = seen.compactMap { flash in
            screenFlashes.min { abs($0 - flash) < abs($1 - flash) }.flatMap { abs($0 - flash) <= nearest ? $0 - flash : nil }
        }.sorted()
        guard !lags.isEmpty, lags.count * 2 >= seen.count else { return nil }
        return lags[lags.count / 2]
    }

    static let nearest = 0.5

    /// Why the screen file fails against the flashes the feed saw within `span` (`screenFileLag`); nil when it passes.
    public static func screenFileFailure(screenFlashes: [Double], seen: [Double], within span: ClosedRange<Double>) -> String? {
        let seenWhileRecording = seen.filter(span.contains).count
        guard seenWhileRecording > 0 else { return "the feed saw no flash while it recorded (the rig's), so it is not judged" }
        guard let lag = screenFileLag(screenFlashes: screenFlashes, seen: seen, within: span) else {
            return String(format: "fewer than half of the %d flashes the feed saw while it recorded are in it within %.0f ms",
                          seenWhileRecording, nearest * 1000)
        }
        guard abs(lag) > EndToEndValues.screenFileLagLimit else { return nil }
        return String(format: "its flashes lie %+.1f ms from the feed's screenshots", lag * 1000)
    }

    /// The time of the first frame whose frame counter is each feed frame's number or later (a frame may be missing), read by
    /// `FrameCounter.read`, for the feed frames from the file's first counter to its last (the feed runs before and after
    /// the recording).
    public static func frameTimes(ofFeedFrames feedFrames: [Int], counters: [Int?], times: [Double]) -> [Double] {
        let read = counters.compactMap { $0 }
        guard let first = read.min(), let last = read.max() else { return [] }
        return feedFrames.filter { (first...last).contains($0) }.compactMap { number in
            counters.firstIndex { ($0 ?? .min) >= number }.map { times[$0] }
        }
    }

    /// As `frameTimes`, on a calibration run's capture times: halfway between the capture of the frame before the first
    /// one showing each feed frame and that one, as the feed frame came between them (the first frame alone has none
    /// before it).
    public static func betweenFrameTimes(ofFeedFrames feedFrames: [Int], counters: [Int?], times: [Double]) -> [Double] {
        let read = counters.compactMap { $0 }
        guard let first = read.min(), let last = read.max() else { return [] }
        return feedFrames.filter { (first...last).contains($0) }.compactMap { number in
            counters.firstIndex { ($0 ?? .min) >= number }.map { between(times, before: $0) }
        }
    }

    /// Halfway between frame `index`'s time and the one before; its own time for the first frame.
    static func between(_ times: [Double], before index: Int) -> Double {
        index > 0 ? (times[index - 1] + times[index]) / 2 : times[index]
    }

    /// Each decoded frame's capture time from a calibration run's file entry (`frameCaptureTimes`), by its time in the file
    /// (seconds from its first frame) counted in ticks; nil when one lies beyond them.
    public static func captureTimes(ofFrameTimes frameTimes: [Double], kept: [Double]) -> [Double]? {
        var captured: [Double] = []
        for time in frameTimes {
            let index = Int((time * FileCheck.framesPerSecond).rounded())
            guard kept.indices.contains(index) else { return nil }
            captured.append(kept[index])
        }
        return captured
    }

    /// For each feed frame from the file's first counter to its last (the feed runs before and after the recording),
    /// where the camera file first shows it (`frameTimes`) less its stamp (`stamps`, alike in order, on the same clock).
    public static func placements(ofFeedFrames feedFrames: [Int], stamps: [Double], counters: [Int?], times: [Double]) -> [Double] {
        let read = counters.compactMap { $0 }
        guard let first = read.min(), let last = read.max() else { return [] }
        return zip(feedFrames, stamps).compactMap { number, stamp in
            guard (first...last).contains(number) else { return nil }
            return counters.firstIndex { ($0 ?? .min) >= number }.map { times[$0] - stamp }
        }
    }

    /// The first flash whose feed frame (`placements`) does not lie within `cameraPlacementTolerance` either way of its
    /// stamp less the picture delay (a frame shows at the tick nearest it), or fewer than `lineUpLeast` flashes; nil
    /// when every one does. Each flash is judged against its own stamp, no other file's.
    public static func placementFailure(_ placements: [Double], pictureDelay: Double) -> String? {
        guard placements.count >= EndToEndValues.lineUpLeast else {
            return "\(placements.count) flashes' feed frames in the camera file, fewer than \(EndToEndValues.lineUpLeast)"
        }
        for (index, placement) in placements.enumerated() {
            let placed = placement + pictureDelay
            if abs(placed) > EndToEndValues.cameraPlacementTolerance {
                return String(format: "flash %d of %d: its feed frame lies %+.1f ms from where the feed stamped it less the picture delay, outside half a frame either way",
                              index + 1, placements.count, placed * 1000)
            }
        }
        return nil
    }
}

/// ffprobe's list of a video track's frame times, `-show_entries frame=pts_time -of csv=p=0`.
public enum FfprobeFrames {
    /// Each frame's time, the line's first field: a key frame's line ends in a comma.
    public static func times(csv: String) -> [Double] {
        csv.split(whereSeparator: \.isNewline).compactMap { $0.split(separator: ",").first.flatMap { Double($0) } }
    }
}

/// How many of a scenario's checks of one kind were judged, and why the others were not: a skip is the rig's (the
/// VM's audio shifted, the relay's tap went unheard), so skips alone never make a scenario pass.
public struct JudgedCount: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case cameraRuns = "camera runs"
        case microphoneRuns = "microphone runs"
        case clickLineUp = "click line-up"
        case playedClicks = "played clicks"
    }

    public var kind: Kind
    public private(set) var judged = 0
    public private(set) var skips: [String] = []

    public init(_ kind: Kind) { self.kind = kind }

    public mutating func judge() { judged += 1 }
    public mutating func skip(_ why: String) { skips.append(why) }

    /// "microphone runs: 5 judged, 1 skipped (the VM's audio shifted)".
    public var line: String {
        "\(kind.rawValue): \(judged) judged, \(skips.count) skipped" + (skips.isEmpty ? "" : " (\(skips.joined(separator: "; ")))")
    }

    /// The failure when fewer than `least` were judged.
    public func failure(least: Int) -> String? {
        guard judged < least else { return nil }
        return "\(kind.rawValue): too few judged: \(judged) of \(judged + skips.count), at least \(least), "
            + (skips.isEmpty ? "none skipped" : "the rig's: " + skips.joined(separator: "; "))
    }
}
