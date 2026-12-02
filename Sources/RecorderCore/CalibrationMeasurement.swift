import Foundation
import RecorderLogic

/// A calibration run's result (D94): the values measured, how many of the signals agreed on each, and the cameras
/// and microphones recorded that have none, by name.
public struct CalibrationOutcome: Sendable {
    public var calibration: Calibration
    /// How many flashes agreed on each camera's value, by unique ID, and how many calibration tones on each
    /// microphone's, by UID; out of `flashesShown` and `tonesAimed`.
    public var flashesAgreeing: [String: Int]
    public var tonesAgreeing: [String: Int]
    public var flashesShown: Int
    public var tonesAimed: Int
    public var camerasNotMeasured: [NotMeasured]
    public var microphonesNotMeasured: [NotMeasured]
    /// Whether calibration tones were played: not on a speaker that is not built in or wired.
    public var tonesPlayed: Bool { tonesAimed > 0 }

    public init(
        calibration: Calibration, flashesAgreeing: [String: Int] = [:], tonesAgreeing: [String: Int] = [:],
        flashesShown: Int, tonesAimed: Int, camerasNotMeasured: [NotMeasured], microphonesNotMeasured: [NotMeasured]
    ) {
        self.calibration = calibration
        self.flashesAgreeing = flashesAgreeing
        self.tonesAgreeing = tonesAgreeing
        self.flashesShown = flashesShown
        self.tonesAimed = tonesAimed
        self.camerasNotMeasured = camerasNotMeasured
        self.microphonesNotMeasured = microphonesNotMeasured
    }
}

/// A source the run measured no value for, by name, with its largest group of agreeing signals, if any.
public struct NotMeasured: Equatable, Sendable {
    public var name: String
    public var best: CalibrationAnalysis.Agreement?

    public init(_ name: String, best: CalibrationAnalysis.Agreement? = nil) {
        self.name = name
        self.best = best
    }
}

public enum CalibrationMeasurement {
    /// The picture delays kept: a camera's frames wait at most `cameraDecisionDelay` for their tick.
    public static let pictureDelays = 0.0...0.4
    /// The audio input delays kept: a little below 0 is the speaker's reported delay being a little off; more means
    /// the reference is wrong.
    public static let audioInputDelays = -0.02...0.8

    /// Each recorded camera's picture delay and each audio input's audio input delay, from its first file, against
    /// the flashes and calibration tones (seconds on the recording's shared clock); `formats` are the camera files'
    /// formats, by file name. A camera's flashes agree within one frame of its format.
    public static func measure(
        folder: URL, manifest: RecordingManifest, flashes: [Double], tones: [Double], formats: [String: CameraFormat], day: String
    ) async throws -> CalibrationOutcome {
        var outcome = CalibrationOutcome(
            calibration: Calibration(), flashesShown: flashes.count, tonesAimed: tones.count,
            camerasNotMeasured: [], microphonesNotMeasured: [])
        var seen = Set<String>()
        for file in manifest.cameraFiles where seen.insert(file.cameraUniqueID).inserted {
            guard let format = formats[file.name] else {
                outcome.camerasNotMeasured.append(NotMeasured(file.camera))
                continue
            }
            let (times, lumas) = try await CalibrationReader.brightness(of: folder.appending(path: file.name))
            let found = CalibrationAnalysis.flashes(times: times.map { $0 + file.start }, lumas: lumas)
            let agreed = CalibrationAnalysis.delay(of: found, aimed: flashes, agreement: 1 / format.maxFramesPerSecond)
            if let agreed, agreed.agreeing >= CalibrationAnalysis.signalsNeeded, pictureDelays.contains(agreed.delay) {
                outcome.calibration.cameras.append(Calibration.Camera(
                    uniqueID: file.cameraUniqueID, name: file.camera, format: format.description, pictureDelay: agreed.delay,
                    measured: day))
                outcome.flashesAgreeing[file.cameraUniqueID] = agreed.agreeing
            } else {
                outcome.camerasNotMeasured.append(NotMeasured(file.camera, best: agreed))
            }
        }
        for file in manifest.audioFiles {
            guard let uid = file.audioSourceUID, seen.insert(uid).inserted else { continue }
            let (samples, sampleRate) = try await CalibrationReader.sound(of: folder.appending(path: file.name))
            let found = CalibrationAnalysis.tones(samples: samples, start: file.start, sampleRate: sampleRate, aimed: tones)
            let agreed = CalibrationAnalysis.delay(of: found, aimed: tones, agreement: CalibrationAnalysis.toneAgreement)
            if let agreed, agreed.agreeing >= CalibrationAnalysis.signalsNeeded, audioInputDelays.contains(agreed.delay) {
                outcome.calibration.microphones.append(Calibration.Microphone(
                    uid: uid, name: file.audioSource, audioInputDelay: agreed.delay, measured: day))
                outcome.tonesAgreeing[uid] = agreed.agreeing
            } else {
                outcome.microphonesNotMeasured.append(NotMeasured(file.audioSource, best: agreed))
            }
        }
        return outcome
    }
}
