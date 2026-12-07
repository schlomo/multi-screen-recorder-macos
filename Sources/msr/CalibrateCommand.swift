import AppKit
import ArgumentParser
import Foundation
import RecorderCore
import RecorderLogic

extension CommandLineInterface {
    struct Calibrate: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Measure how late each camera's picture and each microphone's sound come, so recordings are lip-synced.",
            discussion: "Runs the ready check, starts recording into a throwaway folder and asks you to point each camera at a screen "
                + "or at you and press Return (a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen; for a camera that saw no flash, hold a white sheet of paper in front of it and run it again). "
                + "Then the screens flash "
                + "white for about 20 seconds, with a calibration tone from the speaker each time. "
                + "It prints a table of each camera, audio input and the system audio with its delay, how many signals agreed and the result. "
                + "What it measured goes into the calibration file beside the settings. A camera without a value is recorded as it comes. "
                + "Exits 0 when the run completed and saved what it measured, whichever sources were measured (the calibration file has the detail), "
                + "1 when not ready (its ready check also needs the screen unlocked), when the screen was locked as the flashes were to start, or when the run stopped by itself before the flashes' result (\(CalibrationRun.Stopped.waitLimitMinutes) minutes at the prompt, or low disk space), "
                + "3 when the run failed (it could not record or could not save), 130 when Ctrl-C, SIGTERM or SIGHUP ended it (the folder deleted). "
                + "With msr --debug calibrate it keeps the throwaway recording folder, prints its path and, per source, what it looked for and found.")

        @OptionGroup var flags: SettingsFlags

        @Flag(help: "Flash once the recording's files have started, without asking: for a fixed setup whose cameras see a screen.")
        var unattended = false

        /// Never called: `main` runs `msr calibrate` in the event loop, through `CalibrateCommandDelegate`.
        func run() async throws {
            preconditionFailure("msr calibrate runs in the event loop")
        }
    }
}

@MainActor
final class CalibrateCommandDelegate: NSObject, NSApplicationDelegate {
    private let command: CommandLineInterface.Calibrate
    private(set) var exitStatus: Int32 = 0
    private var signalSources: [any DispatchSourceSignal] = []
    /// From the ready check passed on.
    private var steps: CalibrateCommandSteps?

    init(command: CommandLineInterface.Calibrate) {
        self.command = command
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            exitStatus = await calibrate()
            NSApp.stop(nil)
            if let event = NSEvent.otherEvent(
                with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, subtype: 0, data1: 0, data2: 0) {
                NSApp.postEvent(event, atStart: true)
            }
        }
    }

    /// Any quit (logout, restart, shutdown, Cmd-Q): the run ends first, so its throwaway folder is deleted, and exits 130.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let steps else { return .terminateNow }
        steps.quit { exit(CalibrateCommandSteps.interruptedExitCode) }
        return .terminateLater
    }

    private func calibrate() async -> Int32 {
        let settings: Settings
        let home: URL
        do {
            settings = try command.flags.effectiveSettings(from: standardSettingsFile())
            home = try homeFolderOrExit()
        } catch {
            return CommandLineInterface.exitCode(for: error).rawValue
        }
        let facts = await probeReadyCheckFacts(proof: .captureOneFrame, settings: settings, homeFolder: home)
        let result = CalibrateCommandSteps.readyCheck(facts, settings: settings, screenIsLocked: CalibrationSignals.screenIsLocked)
        printError(runningVersion.banner + WhatWillBeRecorded(settings: settings, facts: facts).text + "\n" + result.text)
        guard result.isReady else { return CalibrateCommandSteps.notReadyExitCode }
        if !CalibrationSignals.outputIsWired {
            printError("The speaker is not built in or wired (Bluetooth, AirPlay, virtual), so its delay is not known: the microphones are not measured.\n")
        }
        tellCalibrationNotes(CalibrationFile(homeFolder: home).load().notes)
        let steps = CalibrateCommandSteps(
            run: CalibrationRun(keepsFolder: RecorderLog.isDebug) { printError($0 + "\n") }, unattended: command.unattended,
            tell: printError)
        self.steps = steps
        signalSources = onStopSignals { steps.interrupt() }
        return await steps.calibrate(
            startRecording: CalibrationRun.recorder(settings: settings, homeFolder: home, readyCheckFacts: facts),
            save: { tellCalibrationNotes(try CalibrationFile(homeFolder: home).save(merging: $0)) })
    }
}

/// `msr calibrate` once the ready check passed: the run's recording starts, the prompt waits for Return (not with
/// `--unattended`), then the signals, the measurement, the save and the result; each step's lines go to `tell`.
@MainActor
final class CalibrateCommandSteps {
    static let prompt = "Point the cameras at you or at a screen, as you would for a recording (a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen). Then press Return."

    /// `msr calibrate`'s ready check, printed before the run: `msr check`'s and the screen unlocked.
    static func readyCheck(_ facts: ReadyCheckFacts, settings: Settings, screenIsLocked: Bool) -> ReadyCheckResult {
        ReadyCheck.evaluate(facts, settings: settings).calibrating(screenIsLocked: screenIsLocked)
    }
    /// How a run that stopped by itself says to start another.
    static let again = "Run msr calibrate again"
    /// How a run says the wait at the prompt ran its limit.
    static let waitLimitText = "Stopped after \(CalibrationRun.Stopped.waitLimitMinutes) minutes at the prompt."
    /// 128 + SIGINT, as a shell reports a command ended by Ctrl-C.
    static let interruptedExitCode: Int32 = 130
    /// Not ready, as the ready check's exit, also for a run that stopped by itself before its result.
    static let notReadyExitCode: Int32 = 1

    private let run: CalibrationRun
    private let unattended: Bool
    private let tell: @MainActor (String) -> Void
    private let pressReturn: @Sendable () async -> Void
    private var stopRequests = StopRequests()

    init(
        run: CalibrationRun, unattended: Bool, tell: @escaping @MainActor (String) -> Void,
        pressReturn: @escaping @Sendable () async -> Void = { await Task.detached { _ = readLine() }.value }
    ) {
        self.run = run
        self.unattended = unattended
        self.tell = tell
        self.pressReturn = pressReturn
    }

    /// Ctrl-C, SIGTERM or SIGHUP, told as `msr record` tells a stop: the first ends the run, its recording stopped and
    /// its folder gone as at the run's end, and `calibrate` returns 130; a later one only says the stop goes on.
    func interrupt() {
        let first = !stopRequests.isStopping
        tell(stopRequests.request() + "\n")
        guard first else { return }
        Task { await run.cancel() }
    }

    /// A quit (logout, restart, shutdown), which would end the process: the run ends as at Ctrl-C, its folder gone,
    /// then `end` lets the process end.
    func quit(then end: @escaping @MainActor () -> Void) {
        interrupt()
        Task {
            await run.cancel()
            end()
        }
    }

    /// The run, to its exit status: 0 measured and saved, 1 not ready (the screen locked as the flashes are to start) or
    /// stopped by itself, 3 failed, 130 interrupted.
    func calibrate(startRecording: CalibrationRun.StartRecording, save: (Calibration) throws -> Void) async -> Int32 {
        guard !stopRequests.isStopping else { return Self.interruptedExitCode }
        defer {
            if let line = run.keptFolderLine { tell(line + "\n") }
        }
        do {
            try run.start(startRecording)
            if !unattended {
                tell(Self.prompt + "\n")
                guard await run.waitAtThePrompt(until: pressReturn) else { throw run.stopped ?? CancellationError() }
            }
            tell("Calibrating…\n")
            let outcome = try await run.measure()
            // The interrupt's own cancel of the run is queued in a task and may not have reached it yet.
            if stopRequests.isStopping { throw CancellationError() }
            try save(outcome.calibration)
            tell(CalibrationResultRow.text(outcome.rows) + outcome.errors.map { $0 + "\n" }.joined())
            if RecorderLog.isDebug { tell(outcome.details.map { $0 + "\n" }.joined()) }
            return 0
        } catch {
            await run.cancel()
            if stopRequests.isStopping { return Self.interruptedExitCode }
            if let stopped = run.stopped {
                tell(stopped.text(waitLimit: Self.waitLimitText, again: Self.again) + "\n")
                return Self.notReadyExitCode
            }
            tell("Error: \(ErrorDetail(error).text)\n")
            // A locked screen is a missing precondition, not a failed run.
            return error is ScreenLocked ? Self.notReadyExitCode : recordingEndedWithErrorExitCode
        }
    }
}

private func printError(_ text: String) {
    StandardErrorWriter.shared.write(text)
}
