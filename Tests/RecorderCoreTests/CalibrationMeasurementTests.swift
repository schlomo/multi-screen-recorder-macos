import Foundation
import Testing
@testable import RecorderCore
@testable import RecorderLogic

/// What a calibration run tells when files cannot be read (D94): the rows say what could not be measured, the errors
/// say why, and no unreadable file fails the others' measurement.
@Suite struct CalibrationMeasurementTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "calibration-measurement-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func manifest(cameraFile: Bool = false, screenFile: Bool = false, microphoneFile: Bool = false, systemAudioFile: Bool = false) -> RecordingManifest {
        var manifest = RecordingManifest(app: "x", started: Date(), timeZone: .current, settings: .defaults)
        if cameraFile {
            manifest.cameraFiles.append(.init(
                name: "t Camera 1 - Osmo.mov", camera: "Osmo", cameraUniqueID: "C1", frameSize: FrameSize(width: 2, height: 2), start: 0,
                timecode: "00:00:00:00"))
        }
        if screenFile {
            manifest.files.append(.init(
                name: "t Screen 1 - LG.mov", screen: "LG", screenUUID: "S1", frameSize: FrameSize(width: 2, height: 2), start: 0,
                timecode: "00:00:00:00"))
        }
        if systemAudioFile {
            manifest.audioFiles.append(.init(
                name: "t Audio 0 - System.mov", audioSource: "System", audioSourceUID: nil, channels: .stereo, start: 0, timecode: "00:00:00:00"))
        }
        if microphoneFile {
            manifest.audioFiles.append(.init(
                name: "t Audio 1 - Razer.mov", audioSource: "Razer", audioSourceUID: "R", channels: .mono(1), start: 0, timecode: "00:00:00:00"))
        }
        return manifest
    }

    /// A readable file with a second of silence, to stand in for a file that is there.
    private func writeReadableFile(named name: String) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let description = AudioFileDescription(source: .systemAudio, recordingStarted: "2026-12-03T10:00:00.000+01:00", app: "tests")
        let writer = try AudioFileWriter(
            url: folder.appending(path: name), description: description, firstTick: 0,
            timecode: Timecode(start: Date(), timeZone: .current))
        let rate = RecorderValues.audioSampleRate
        while try !writer.appendSilence(Int64(rate), at: 0) { try await Task.sleep(for: .milliseconds(1)) }
        try await writer.finish(endPosition: Int64(rate))
    }

    private func osmo(_ state: CameraTracker.Source.State = .recording(FrameSize(width: 2, height: 2))) -> CameraTracker.Source {
        CameraTracker.Source(uniqueID: "C1", number: 1, name: "Osmo", state: state)
    }

    private func measure(_ manifest: RecordingManifest, cameras: [CameraTracker.Source]) async throws -> CalibrationOutcome {
        try await CalibrationMeasurement.measure(
            folder: folder, manifest: manifest, cameras: cameras, flashes: [1, 2, 3], tones: [1, 2, 3],
            formats: ["t Camera 1 - Osmo.mov": CameraFormat(size: FrameSize(width: 2, height: 2), maxFramesPerSecond: 30)], day: "2026-12-03")
    }

    @Test func aCameraFileThatCannotBeReadIsARowAndItsErrorIsTold() async throws {
        let outcome = try await measure(manifest(cameraFile: true), cameras: [osmo()])
        #expect(outcome.rows.map(\.result) == [.noPictureRecorded])
        #expect(outcome.errors.count == 1 && outcome.errors[0].hasPrefix("t Camera 1 - Osmo.mov could not be read: "), "\(outcome.errors)")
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
        try await writeReadableFile(named: "t Audio 0 - System.mov")
        defer { try? FileManager.default.removeItem(at: folder) }
        let outcome = try await measure(manifest(cameraFile: true, screenFile: true, systemAudioFile: true), cameras: [osmo()])
        #expect(outcome.rows.map(\.result) == [.noPictureRecorded, .screenFileUnreadable])
        #expect(outcome.errors.contains { $0.hasPrefix("t Screen 1 - LG.mov could not be read: ") }, "\(outcome.errors)")
        #expect(outcome.calibration.systemAudio == nil)
    }

    @Test func theCameraRowsComeInTheCamerasNumberOrderAlsoThoseWithoutAFile() async throws {
        var manifest = manifest(cameraFile: true)
        manifest.cameraFiles[0].name = "t Camera 2 - Brio.mov"
        manifest.cameraFiles[0].camera = "Brio"
        manifest.cameraFiles[0].cameraUniqueID = "C2"
        let brio = CameraTracker.Source(uniqueID: "C2", number: 2, name: "Brio", state: .recording(FrameSize(width: 2, height: 2)))
        let outcome = try await CalibrationMeasurement.measure(
            folder: folder, manifest: manifest, cameras: [osmo(), brio], flashes: [1], tones: [1],
            formats: ["t Camera 2 - Brio.mov": CameraFormat(size: FrameSize(width: 2, height: 2), maxFramesPerSecond: 30)], day: "d")
        #expect(outcome.rows.map(\.source.number) == [1, 2])
    }

    @Test func aCameraWithoutANumberGivesNoRow() async throws {
        let unnumbered = CameraTracker.Source(uniqueID: "C1", number: nil, name: "Osmo", state: .waiting)
        let outcome = try await measure(manifest(), cameras: [unnumbered])
        #expect(outcome.rows.isEmpty && outcome.errors.isEmpty)
    }

    @Test func aMicrophoneFileThatCannotBeReadGivesItsRowAndTheOtherRowsStay() async throws {
        let outcome = try await measure(manifest(cameraFile: true, microphoneFile: true), cameras: [osmo()])
        #expect(outcome.rows.map(\.result) == [.noPictureRecorded, .noSoundRecorded])
        #expect(outcome.errors.contains { $0.hasPrefix("t Audio 1 - Razer.mov could not be read: ") }, "\(outcome.errors)")
        #expect(outcome.calibration.microphones.isEmpty)
    }

    @Test func aSystemAudioFileThatCannotBeReadGivesItsRowAndTheOtherRowsStay() async throws {
        try await writeReadableFile(named: "t Screen 1 - LG.mov")
        defer { try? FileManager.default.removeItem(at: folder) }
        let outcome = try await measure(manifest(screenFile: true, microphoneFile: true, systemAudioFile: true), cameras: [])
        #expect(outcome.rows.map(\.result) == [.noSoundRecorded, .noSoundRecorded])
        #expect(outcome.errors.contains { $0.hasPrefix("t Audio 0 - System.mov could not be read: ") }, "\(outcome.errors)")
        #expect(outcome.errors.contains { $0.hasPrefix("t Audio 1 - Razer.mov could not be read: ") }, "\(outcome.errors)")
    }
}
