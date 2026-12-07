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

    private func makeSteps(unattended: Bool = false) -> CalibrateCommandSteps {
        let presses = presses
        let run = CalibrationRun(signals: signals.run, waitLimit: waitLimit.wait) { _ in }
        let steps = CalibrateCommandSteps(
            run: run, unattended: unattended, tell: { self.told.append($0) },
            pressReturn: { for await _ in presses { return } })
        return steps
    }

    private func calibrating(_ steps: CalibrateCommandSteps) -> Task<Int32, Never> {
        Task { await steps.calibrate(startRecording: recordings.start, save: { _ in self.saved += 1 }) }
    }

    private var hasErrorLine: Bool { told.contains { $0.hasPrefix("Error:") } }

    /// The ready check `msr calibrate` prints and stops on: `msr check`'s items, then "Screen unlocked", failing on a
    /// locked screen, which makes it not ready.
    @Test func theReadyCheckIsMsrChecksAndTheScreenUnlocked() {
        let facts = ReadyCheckFacts(
            screenRecording: .granted, microphoneGranted: nil, screens: .success([ScreenInfo(
                name: "LG", pixelSize: FrameSize(width: 3840, height: 2160), pointSize: FrameSize(width: 3840, height: 2160),
                isMain: true, originX: 0, originY: 0)]),
            audioInputs: .success([]),
            outputFolder: .usable(.bytes(100_000_000_000)))
        let check = ReadyCheck.evaluate(facts, settings: .defaults)
        let unlocked = CalibrateCommandSteps.readyCheck(facts, settings: .defaults, screenIsLocked: false)
        #expect(Array(unlocked.items.dropLast()) == check.items)
        #expect(unlocked.items.last.map { ($0.title, $0.passed) } ?? ("", false) == ("Screen unlocked", true))
        #expect(unlocked.isReady && check.isReady, "\(unlocked.text)")
        let locked = CalibrateCommandSteps.readyCheck(facts, settings: .defaults, screenIsLocked: true)
        #expect(!locked.isReady)
        #expect(locked.text.contains("FAIL  Screen unlocked\n      Fix: unlock it: no window shows over the lock screen"), "\(locked.text)")
    }

    @Test func thePromptRecommendsAWhiteSheetOfPaperForACameraThatCannotSeeAScreen() {
        #expect(CalibrateCommandSteps.prompt.contains("a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen"))
    }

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

    /// The screen locked as the flashes are to start, after the ready check found it unlocked (locked at the
    /// prompt, or with `--unattended` before the recording's files started): not ready, as the ready check's screen unlocked would be, not a failed run; the message says when.
    @Test func aScreenLockedAsTheFlashesStartIsNotReady() async throws {
        let calibrating = calibrating(makeSteps(unattended: true))
        try await wait("the recording") { self.recording != nil }
        signals.error = ScreenLocked()
        recording?.commonStartPassed = true
        #expect(await calibrating.value == CalibrateCommandSteps.notReadyExitCode)
        #expect(saved == 0)
        #expect(told.last == "Error: The screen was locked as the flashes were to start: unlock it and calibrate again.\n")
    }
}
