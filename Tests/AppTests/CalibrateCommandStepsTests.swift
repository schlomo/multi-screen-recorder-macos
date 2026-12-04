import Foundation
import RecorderCore
import RecorderLogic
import Testing
@testable import msr

/// `msr calibrate` once the ready check passed (D94): the recording starts, the prompt waits for Return, then the
/// signals and the result. Ctrl-C ends it with exit 130 at any step, telling the stop as `msr record` does and never
/// an error; a run that stopped by itself exits 1.
@MainActor
@Suite final class CalibrateCommandStepsTests {
    private let signals = StandInSignals()
    private let waitLimit = StandInWaitLimit()
    private let recordings = StandInRecordings()
    private var recording: StandInRecording? { recordings.newest }
    private var told: [String] = []
    private var saved = 0
    private let (presses, press) = AsyncStream<Void>.makeStream()

    private func makeSteps(unattended: Bool = false, screenIsLocked: Bool = false) -> CalibrateCommandSteps {
        let presses = presses
        let run = CalibrationRun(signals: signals.run, waitLimit: waitLimit.wait) { _ in }
        let steps = CalibrateCommandSteps(
            run: run, unattended: unattended, tell: { self.told.append($0) }, screenIsLocked: { screenIsLocked },
            pressReturn: { for await _ in presses { return } })
        return steps
    }

    private func calibrating(_ steps: CalibrateCommandSteps) -> Task<Int32, Never> {
        Task { await steps.calibrate(startRecording: recordings.start, save: { _ in self.saved += 1 }) }
    }

    private var hasErrorLine: Bool { told.contains { $0.hasPrefix("Error:") } }

    @Test func theRecordingStartsThenThePromptWaitsForReturnThenTheSignalsAndTheResult() async throws {
        let calibrating = calibrating(makeSteps())
        try await wait("the prompt") { told == [CalibrateCommandSteps.prompt + "\n"] }
        #expect(recordings.started == 1)
        recording?.commonStartPassed = true
        try await Task.sleep(for: .milliseconds(100))
        #expect(!signals.began)
        press.yield()
        try await wait("the signals") { signals.began }
        #expect(told.last == "Calibrating…\n")
        signals.ends = true
        #expect(await calibrating.value == 0)
        #expect(saved == 1)
        #expect(!hasErrorLine)
        #expect(!FileManager.default.fileExists(atPath: try #require(recording?.folder).path))
    }

    @Test func unattendedItFlashesWithoutAPrompt() async throws {
        let calibrating = calibrating(makeSteps(unattended: true))
        try await wait("the signals") {
            recording?.commonStartPassed = true
            return signals.began
        }
        signals.ends = true
        #expect(await calibrating.value == 0)
        #expect(!told.contains(CalibrateCommandSteps.prompt + "\n"))
    }

    @Test func ctrlCAtThePromptStopsTheRecordingDeletesTheFolderAndExits130() async throws {
        let steps = makeSteps()
        let calibrating = calibrating(steps)
        try await wait("the prompt") { !told.isEmpty }
        let folder = try #require(recording?.folder)
        steps.interrupt()
        steps.interrupt()
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(told.contains(StopRequests.stopping + "\n"))
        #expect(told.contains(StopRequests.stillFinalizing + "\n"))
        #expect(!hasErrorLine, "\(told)")
        #expect(saved == 0)
        #expect(recording?.stops == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// SIGHUP (a closed terminal) takes Ctrl-C's path: exit 130, the folder deleted.
    @Test func sighupEndsTheRunAsCtrlCDoes() async throws {
        let steps = makeSteps()
        let calibrating = calibrating(steps)
        try await wait("the prompt") { !told.isEmpty }
        let folder = try #require(recording?.folder)
        let sources = onStopSignals { steps.interrupt() }
        defer {
            sources.forEach { $0.cancel() }
            for signalNumber in [SIGINT, SIGTERM, SIGHUP] { signal(signalNumber, SIG_DFL) }
        }
        try await Task.sleep(for: .milliseconds(100))
        kill(getpid(), SIGHUP)
        try await wait("the stop by SIGHUP") { told.contains(StopRequests.stopping + "\n") }
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(told.contains(StopRequests.stopping + "\n"))
        #expect(!hasErrorLine, "\(told)")
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// A quit (logout, restart, shutdown) ends the run as Ctrl-C does, then lets the process end.
    @Test func aQuitEndsTheRunThenLetsTheProcessEnd() async throws {
        let steps = makeSteps()
        let calibrating = calibrating(steps)
        try await wait("the prompt") { !told.isEmpty }
        let folder = try #require(recording?.folder)
        var ended = false
        steps.quit { ended = true }
        try await wait("the process's end") { ended }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(!hasErrorLine, "\(told)")
    }

    /// Return pressed while the recording stops after Ctrl-C changes nothing.
    @Test func returnWhileItStopsAfterCtrlCChangesNothing() async throws {
        let steps = makeSteps()
        let calibrating = calibrating(steps)
        try await wait("the prompt") { !told.isEmpty }
        recording?.holdsStop = true
        steps.interrupt()
        try await wait("the stop") { recording?.stops == 1 }
        press.yield()
        try await Task.sleep(for: .milliseconds(50))
        recording?.holdsStop = false
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(saved == 0)
        #expect(!signals.began)
        #expect(!told.contains("Calibrating…\n"), "\(told)")
        #expect(!hasErrorLine, "\(told)")
    }

    /// Ctrl-C in the last moment, as the run ends after its measurement: nothing is saved.
    @Test func ctrlCAsTheRunEndsAfterItsMeasurementSavesNothing() async throws {
        let steps = makeSteps(unattended: true)
        let calibrating = calibrating(steps)
        try await wait("the recording") { self.recording != nil }
        let recording = try #require(recording)
        recording.onStop = { if recording.stops == 2 { recording.holdsStop = true } }
        recording.commonStartPassed = true
        signals.ends = true
        try await wait("the run's end") { recording.stops == 2 }
        steps.interrupt()
        recording.holdsStop = false
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(saved == 0)
        #expect(told.allSatisfy { !$0.contains("Source") }, "\(told)")
        #expect(!hasErrorLine, "\(told)")
    }

    /// Ctrl-C arriving through the main queue as the run's recording stops at its end: the run's own cancel is still
    /// queued when the measurement returns, yet nothing is saved.
    @Test func ctrlCQueuedOnTheMainQueueAsTheRunEndsSavesNothing() async throws {
        let steps = makeSteps(unattended: true)
        let calibrating = calibrating(steps)
        try await wait("the recording") { self.recording != nil }
        let recording = try #require(recording)
        recording.onStop = { if recording.stops == 2 { DispatchQueue.main.async { steps.interrupt() } } }
        recording.commonStartPassed = true
        signals.ends = true
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(saved == 0)
        #expect(!hasErrorLine, "\(told)")
    }

    @Test func ctrlCDuringTheSignalsExits130WithoutAnError() async throws {
        let steps = makeSteps(unattended: true)
        let calibrating = calibrating(steps)
        try await wait("the signals") {
            recording?.commonStartPassed = true
            return signals.began
        }
        steps.interrupt()
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(!hasErrorLine, "\(told)")
        #expect(saved == 0)
    }

    /// After the last flash, while the recording stops: nothing is saved and no result printed.
    @Test func ctrlCAfterTheLastFlashSavesNothing() async throws {
        let steps = makeSteps(unattended: true)
        let calibrating = calibrating(steps)
        try await wait("the recording") { recording != nil }
        recording?.holdsStop = true
        recording?.commonStartPassed = true
        signals.ends = true
        try await wait("the stop") { recording?.stops == 1 }
        steps.interrupt()
        try await Task.sleep(for: .milliseconds(50))
        recording?.holdsStop = false
        #expect(await calibrating.value == CalibrateCommandSteps.interruptedExitCode)
        #expect(saved == 0)
        #expect(told.allSatisfy { !$0.contains("Source") }, "\(told)")
        #expect(!hasErrorLine, "\(told)")
    }

    @Test func aWaitAtThePromptThatRanItsLimitExits1() async throws {
        let calibrating = calibrating(makeSteps())
        try await wait("the prompt") { !told.isEmpty }
        waitLimit.isReached = true
        #expect(await calibrating.value == 1)
        #expect(told.last == "Stopped after 10 minutes at the prompt. Run msr calibrate again to continue.\n")
        #expect(saved == 0)
    }

    /// `--unattended` on a locked screen is refused before the recording starts.
    @Test func unattendedOnALockedScreenIsRefusedBeforeTheRecordingStarts() async {
        #expect(await calibrating(makeSteps(unattended: true, screenIsLocked: true)).value == CalibrateCommandSteps.notReadyExitCode)
        #expect(recordings.started == 0)
        #expect(told == ["Error: The screen is locked: unlock it to calibrate.\n"])
    }

    /// The screen locked as the flashes are to start: not ready, like a locked screen before, not a failed run.
    @Test func aScreenLockedAsTheFlashesStartIsNotReady() async throws {
        let calibrating = calibrating(makeSteps(unattended: true))
        try await wait("the recording") { self.recording != nil }
        signals.error = ScreenLocked()
        recording?.commonStartPassed = true
        #expect(await calibrating.value == CalibrateCommandSteps.notReadyExitCode)
        #expect(saved == 0)
        #expect(told.last == "Error: The screen is locked: unlock it to calibrate.\n")
    }
}
