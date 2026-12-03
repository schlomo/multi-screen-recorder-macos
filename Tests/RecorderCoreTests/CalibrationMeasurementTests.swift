import Foundation
import Testing
@testable import RecorderCore
@testable import RecorderLogic

/// What a calibration run tells when files cannot be read (D94): the rows say what could not be measured, the errors
/// say why, and no unreadable file fails the others' measurement.
@Suite struct CalibrationMeasurementTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "calibration-measurement-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func manifest(cameraFile: Bool = false, screenFile: Bool = false) -> RecordingManifest {
        var manifest = RecordingManifest(app: "x", started: Date(), timeZone: .current, settings: .defaults)
        if cameraFile {
            manifest.cameraFiles.append(.init(
                name: "Camera 1 - Osmo.mov", camera: "Osmo", cameraUniqueID: "C1", frameSize: FrameSize(width: 2, height: 2), start: 0,
                timecode: "00:00:00:00"))
        }
        if screenFile {
            manifest.files.append(.init(
                name: "Screen 1 - LG.mov", screen: "LG", screenUUID: "S1", frameSize: FrameSize(width: 2, height: 2), start: 0,
                timecode: "00:00:00:00"))
            manifest.audioFiles.append(.init(
                name: "Audio 0 - System.mov", audioSource: "System", audioSourceUID: nil, channels: .stereo, start: 0, timecode: "00:00:00:00"))
        }
        return manifest
    }

    private func osmo(_ state: CameraTracker.Source.State = .recording(FrameSize(width: 2, height: 2))) -> CameraTracker.Source {
        CameraTracker.Source(uniqueID: "C1", number: 1, name: "Osmo", state: state)
    }

    private func measure(_ manifest: RecordingManifest, cameras: [CameraTracker.Source]) async throws -> CalibrationOutcome {
        try await CalibrationMeasurement.measure(
            folder: folder, manifest: manifest, cameras: cameras, flashes: [1, 2, 3], tones: [1, 2, 3],
            formats: ["Camera 1 - Osmo.mov": CameraFormat(size: FrameSize(width: 2, height: 2), maxFramesPerSecond: 30)], day: "2026-12-03")
    }

    @Test func aCameraFileThatCannotBeReadIsARowAndItsErrorIsTold() async throws {
        let outcome = try await measure(manifest(cameraFile: true), cameras: [osmo()])
        #expect(outcome.rows.map(\.result) == [.noPictureRecorded])
        #expect(outcome.errors.count == 1 && outcome.errors[0].hasPrefix("Camera 1 - Osmo.mov could not be read: "), "\(outcome.errors)")
        #expect(!outcome.everyCameraMeasured)
    }

    @Test func aRecordedCameraWithoutAFileIsARowAndNotMeasured() async throws {
        let outcome = try await measure(manifest(), cameras: [osmo()])
        #expect(outcome.rows.map(\.result) == [.noPictureRecorded])
        #expect(outcome.errors == ["Osmo: no file was recorded"])
        #expect(!outcome.everyCameraMeasured)
        let notRecorded = try await measure(manifest(), cameras: [osmo(.notRecorded)])
        #expect(notRecorded.rows.isEmpty)
    }

    @Test func aScreenFileThatCannotBeReadGivesTheSystemAudioItsResultAndKeepsTheOtherRows() async throws {
        let outcome = try await measure(manifest(cameraFile: true, screenFile: true), cameras: [osmo()])
        #expect(outcome.rows.map(\.result) == [.noPictureRecorded, .screenFileUnreadable])
        #expect(outcome.errors.contains { $0.hasPrefix("Screen 1 - LG.mov could not be read: ") }, "\(outcome.errors)")
        #expect(outcome.calibration.systemAudio == nil)
    }
}
