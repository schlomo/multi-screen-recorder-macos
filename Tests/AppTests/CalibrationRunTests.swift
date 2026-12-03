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
    private let signals = StandInSignals()
    private let waitLimit = StandInWaitLimit()
    private let recordings = StandInRecordings()
    private var recording: StandInRecording? { recordings.newest }
    private var stoppedByItself: [CalibrationRun.Stopped] = []
    private var events: [String] = []

    private func started(keepsFolder: Bool = false) throws -> CalibrationRun {
        let run = CalibrationRun(
            keepsFolder: keepsFolder, signals: signals.run, waitLimit: waitLimit.wait,
            measuring: { self.events.append("measuring") }, stoppedByItself: { self.stoppedByItself.append($0) }) { _ in }
        try run.start(recordings.start)
        recording?.onStop = { self.events.append("stop") }
        return run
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
        let run = CalibrationRun(signals: signals.run, waitLimit: waitLimit.wait) { _ in }
        var folder: URL?
        #expect(throws: CannotStart.self) {
            try run.start { scratch, _ in
                folder = scratch
                throw CannotStart()
            }
        }
        #expect(!FileManager.default.fileExists(atPath: try #require(folder).path))
    }

    /// Return after Ctrl-C, while the run stops: the run has ended, so it measures nothing (and does not crash).
    @Test func measuringARunThatEndedThrows() async throws {
        let run = try started()
        await run.cancel()
        await #expect(throws: CancellationError.self) { try await run.measure() }
        #expect(!signals.began)
    }

    /// Ended after the last flash, while the recording stops, the run gives no outcome: nothing is saved or shown.
    /// The measuring starts as the last flash is over, before the stop, so the wizard's Cancel is disabled from then on.
    @Test func aRunCancelledAfterTheLastFlashGivesNoOutcome() async throws {
        let run = try started()
        let folder = try #require(run.folder)
        recording?.commonStartPassed = true
        recording?.holdsStop = true
        signals.ends = true
        let measuring = Task { try await run.measure() }
        try await wait("the stop") { recording?.stops == 1 }
        #expect(events == ["measuring", "stop"])
        let cancelling = Task { await run.cancel() }
        try await Task.sleep(for: .milliseconds(50))
        recording?.holdsStop = false
        await #expect(throws: CancellationError.self) { try await measuring.value }
        await cancelling.value
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// The screen locked as the flashes are to start: the run ends, its recording stopped and its folder deleted.
    @Test func signalsThatAreRefusedEndTheRunAndDeleteTheFolder() async throws {
        let run = try started()
        let folder = try #require(run.folder)
        recording?.commonStartPassed = true
        signals.error = ScreenLocked()
        await #expect(throws: ScreenLocked.self) { try await run.measure() }
        #expect(recording?.stops == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// A wait for the signals left open stops after its limit: about 6 GB an hour would go to the boot volume.
    @Test func theWaitStopsAtItsLimitAndDeletesTheFolder() async throws {
        let run = try started()
        let folder = try #require(run.folder)
        waitLimit.isReached = true
        try await wait("the stop") { !stoppedByItself.isEmpty }
        #expect(stoppedByItself == [.waitLimit])
        #expect(run.stopped == .waitLimit)
        #expect(recording?.stops == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        await #expect(throws: CalibrationRun.Stopped.waitLimit) { try await run.measure() }
    }

    @Test func theWaitLimitDoesNotStopTheSignals() async throws {
        let run = try started()
        recording?.commonStartPassed = true
        let measuring = Task { try await run.measure() }
        try await wait("the signals") { signals.began }
        waitLimit.isReached = true
        try await Task.sleep(for: .milliseconds(50))
        signals.ends = true
        _ = try await measuring.value
        #expect(stoppedByItself.isEmpty && run.stopped == nil)
    }

    @Test func lowDiskSpaceStopsTheWait() async throws {
        let run = try started()
        let folder = try #require(run.folder)
        run.lowDiskSpace(false)
        #expect(run.stopped == nil)
        run.lowDiskSpace(true)
        try await wait("the stop") { !stoppedByItself.isEmpty }
        #expect(stoppedByItself == [.lowDiskSpace])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func lowDiskSpaceDuringTheSignalsEndsTheRunWithItsReason() async throws {
        let run = try started()
        recording?.commonStartPassed = true
        let measuring = Task { try await run.measure() }
        try await wait("the signals") { signals.began }
        run.lowDiskSpace(true)
        await #expect(throws: CalibrationRun.Stopped.lowDiskSpace) { try await measuring.value }
        #expect(recording?.stops == 1)
    }

    @Test func thePromptWaitsForReturnOrTheRunsEnd() async throws {
        let run = try started()
        #expect(await run.waitAtThePrompt(until: {}))
        let (presses, press) = AsyncStream<Void>.makeStream()
        let waiting = Task { await run.waitAtThePrompt(until: { for await _ in presses { return } }) }
        try await Task.sleep(for: .milliseconds(30))
        await run.cancel()
        #expect(await waiting.value == false)
        press.finish()
    }

    @Test func aRunThatStoppedByItselfSaysWhyAndHowToGoOn() {
        #expect(CalibrationRun.Stopped.waitLimit.text(waitLimit: StartModel.calibrationWaitLimitText, again: StartModel.calibrationAgain)
            == "The preview stopped after 10 minutes. Close and open Full calibration again to continue.")
        #expect(CalibrationRun.Stopped.waitLimit.text(waitLimit: CalibrateCommandSteps.waitLimitText, again: CalibrateCommandSteps.again)
            == "Stopped after 10 minutes at the prompt. Run msr calibrate again to continue.")
        #expect(CalibrationRun.Stopped.lowDiskSpace.text(waitLimit: CalibrateCommandSteps.waitLimitText, again: CalibrateCommandSteps.again)
            == "Low disk space: the calibration run stopped. Free up disk space. Run msr calibrate again to continue.")
    }
}
