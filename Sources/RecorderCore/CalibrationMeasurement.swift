import Foundation
import RecorderLogic

/// A calibration run's result (D94): the values measured, and the cameras and
/// microphones recorded that have none, by name.
public struct CalibrationOutcome: Sendable {
    public var calibration: Calibration
    public var camerasNotMeasured: [String]
    public var microphonesNotMeasured: [String]
    /// Whether calibration tones were played: not on a speaker that is not built in or wired.
    public var tonesPlayed: Bool

    public init(calibration: Calibration, camerasNotMeasured: [String], microphonesNotMeasured: [String], tonesPlayed: Bool) {
        self.calibration = calibration
        self.camerasNotMeasured = camerasNotMeasured
        self.microphonesNotMeasured = microphonesNotMeasured
        self.tonesPlayed = tonesPlayed
    }
}

public enum CalibrationMeasurement {
    /// The longest picture delay applied: a camera's frames wait at most `cameraDecisionDelay` for their tick.
    public static let longestPictureDelay = 0.4

    /// Each recorded camera's picture delay and each audio input's audio input delay, from its first file, against
    /// the flashes and calibration tones (seconds on the recording's shared clock); `formats` are the camera files' formats, by file name.
    public static func measure(
        folder: URL, manifest: RecordingManifest, flashes: [Double], tones: [Double], formats: [String: CameraFormat], day: String
    ) async throws -> CalibrationOutcome {
        var outcome = CalibrationOutcome(
            calibration: Calibration(), camerasNotMeasured: [], microphonesNotMeasured: [], tonesPlayed: !tones.isEmpty)
        var seen = Set<String>()
        for file in manifest.cameraFiles where seen.insert(file.cameraUniqueID).inserted {
            let (times, lumas) = try await CalibrationReader.brightness(of: folder.appending(path: file.name))
            let found = CalibrationAnalysis.flashes(times: times.map { $0 + file.start }, lumas: lumas)
            if let delay = CalibrationAnalysis.delay(of: found, aimed: flashes), delay >= 0, delay <= longestPictureDelay,
               let format = formats[file.name] {
                outcome.calibration.cameras.append(Calibration.Camera(
                    uniqueID: file.cameraUniqueID, name: file.camera, format: format.description, pictureDelay: delay, measured: day))
            } else {
                outcome.camerasNotMeasured.append(file.camera)
            }
        }
        for file in manifest.audioFiles {
            guard let uid = file.audioSourceUID, seen.insert(uid).inserted else { continue }
            let (samples, sampleRate) = try await CalibrationReader.sound(of: folder.appending(path: file.name))
            let found = CalibrationAnalysis.tones(samples: samples, start: file.start, sampleRate: sampleRate, aimed: tones)
            if let delay = CalibrationAnalysis.delay(of: found, aimed: tones) {
                outcome.calibration.microphones.append(Calibration.Microphone(
                    uid: uid, name: file.audioSource, audioInputDelay: delay, measured: day))
            } else {
                outcome.microphonesNotMeasured.append(file.audioSource)
            }
        }
        return outcome
    }
}
