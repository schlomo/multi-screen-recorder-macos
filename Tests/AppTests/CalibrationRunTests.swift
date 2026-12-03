import Foundation
import RecorderCore
import RecorderLogic
import Testing
@testable import msr

/// A calibration run keeps rolling (D94): its recording starts with the wizard or `msr calibrate`, the signals come on
/// it once the common start passed, and closing the wizard, before or during the countdown, stops the recording and
/// deletes the throwaway folder, unless it is kept.
@MainActor
@Suite final class CalibrationRunTests {
    /// A recording that records nothing; its common start passes when the test says.
    @MainActor final class StandInRecording: CalibrationRecording {
        let folder: URL
        var commonStartPassed = false
        private(set) var stops = 0
        var elapsedSeconds: Double { 0 }
        var cameras: [CameraTracker.Source] { [] }
        var audioSources: [AudioTracker.Source] { [] }
        var cameraFileFormats: [String: CameraFormat] { [:] }

        init(folder: URL) {
            self.folder = folder
        }

        func seconds(sinceStartOfHost host: UInt64) -> Double { Double(host) / 1_000_000_000 }

        func stop() async -> RecordingSummary {
            stops += 1
            return RecordingSummary(
                manifest: RecordingManifest(app: "tests", started: Date(), timeZone: .current, settings: .defaults),
                recordingFolder: folder.path, seconds: 0, manifestWritten: true, problemsAskToReportIt: false, filesEndedByAFullDisk: [])
        }
    }

    /// The signals: they begin, then end when `ends` is set or the run is cancelled.
    @MainActor final class StandInSignals {
        private(set) var began = false
        var ends = false

        func run(lead: Double) async throws -> CalibrationSignals.Times {
            began = true
            while !ends { try await Task.sleep(for: .milliseconds(10)) }
            return CalibrationSignals.Times(flashes: [], tones: [])
        }
    }

    private let signals = StandInSignals()
    private var recording: StandInRecording?

    private func started(keepsFolder: Bool = false) throws -> CalibrationRun {
        let run = CalibrationRun(keepsFolder: keepsFolder, signals: signals.run) { _ in }
        try run.start { folder, _ in
            let recording = StandInRecording(folder: folder)
            self.recording = recording
            return recording
        }
        return run
    }

    private func wait(_ what: String, until condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition(), "\(what) did not come")
    }

    @Test func closingBeforeTheCountdownStopsTheRecordingAndDeletesTheFolder() async throws {
        let run = try started()
        let folder = try #require(run.folder)
        #expect(FileManager.default.fileExists(atPath: folder.path))
        await run.cancel()
        #expect(recording?.stops == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(!signals.began)
    }

    @Test func closingDuringTheCountdownEndsTheSignalsStopsTheRecordingAndDeletesTheFolder() async throws {
        let run = try started()
        let folder = try #require(run.folder)
        recording?.commonStartPassed = true
        let measuring = Task { try await run.measure() }
        try await wait("the signals") { signals.began }
        await run.cancel()
        await #expect(throws: CancellationError.self) { try await measuring.value }
        #expect(recording?.stops == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func theSignalsComeOnceTheCommonStartPassedThenTheFolderIsDeleted() async throws {
        let run = try started()
        let folder = try #require(run.folder)
        let measuring = Task { try await run.measure() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(!signals.began)
        recording?.commonStartPassed = true
        try await wait("the signals") { signals.began }
        signals.ends = true
        let outcome = try await measuring.value
        #expect(outcome.rows.isEmpty)
        #expect(recording?.stops ?? 0 >= 1)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        await run.cancel()
        #expect(run.keptFolder == nil)
    }

    @Test func withDebugTheFolderIsKept() async throws {
        let run = try started(keepsFolder: true)
        let folder = try #require(run.folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        await run.cancel()
        #expect(run.keptFolder == folder)
        #expect(FileManager.default.fileExists(atPath: folder.path))
        #expect(run.keptFolderLine == "The calibration run's recording is kept at \(folder.path(percentEncoded: false))")
    }

    @Test func aRecordingThatCannotStartLeavesNoFolder() throws {
        struct CannotStart: Error {}
        let run = CalibrationRun(signals: signals.run) { _ in }
        var folder: URL?
        #expect(throws: CannotStart.self) {
            try run.start { scratch, _ in
                folder = scratch
                throw CannotStart()
            }
        }
        #expect(!FileManager.default.fileExists(atPath: try #require(folder).path))
    }
}
