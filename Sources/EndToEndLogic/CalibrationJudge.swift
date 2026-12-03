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

    /// The test camera's picture delay in the calibration file: within one frame of `truth`.
    public static func camera(_ calibration: JSONValue?, uniqueID: String, truth: Double) -> Judged {
        let entry = calibration?["cameras"]?.array?.first { $0["uniqueID"]?.string == uniqueID }
        return judge(entry?["pictureDelay"]?.number, truth: truth, within: EndToEndValues.cameraCalibrationTolerance)
    }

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
        guard let low = brightness.min(), let high = brightness.max(), high - low >= EndToEndValues.flashSeenRise else { return [] }
        let middle = (low + high) / 2
        return zip(brightness, brightness.dropFirst()).enumerated().compactMap { index, pair in
            pair.0 < middle && pair.1 >= middle ? times[index + 1] : nil
        }
    }
}
