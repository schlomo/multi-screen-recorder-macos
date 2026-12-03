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
                + "and press Return; a camera that faces you sees a sheet of white paper held in front of it. Then the screens flash "
                + "white for about 20 seconds, with a calibration tone from the speaker each time. "
                + "It prints a table of each camera, audio input and the system audio with its delay, how many signals agreed and the result. "
                + "What it measured goes into the calibration file beside the settings. A camera without a value is recorded as it comes. "
                + "Exits 0 when the run completed and saved what it measured, whichever sources were measured (the calibration file has the detail), "
                + "1 when not ready, 3 when the run failed (it could not record or could not save), 130 when Ctrl-C ended it (the folder deleted). "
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
        let result = ReadyCheck.evaluate(facts, settings: settings)
        printError(runningVersion.banner + WhatWillBeRecorded(settings: settings, facts: facts).text + "\n" + result.text)
        guard result.isReady else { return 1 }
        if !CalibrationSignals.outputIsWired {
            printError("The speaker is not built in or wired (Bluetooth, AirPlay, virtual), so its delay is not known: the microphones are not measured.\n")
        }
        tellCalibrationNotes(CalibrationFile(homeFolder: home).load().notes)
        let run = CalibrationRun(keepsFolder: RecorderLog.isDebug) { printError($0 + "\n") }
        defer {
            if let line = run.keptFolderLine { printError(line + "\n") }
        }
        do {
            try run.start(CalibrationRun.recorder(settings: settings, homeFolder: home, readyCheckFacts: facts))
            endOnInterrupt(run)
            if !command.unattended {
                printError(Self.prompt + "\n")
                _ = await Task.detached { readLine() }.value
            }
            printError("Calibrating…\n")
            let outcome = try await run.measure()
            tellCalibrationNotes(try CalibrationFile(homeFolder: home).save(merging: outcome.calibration))
            printError(CalibrationResultRow.text(outcome.rows) + outcome.errors.map { $0 + "\n" }.joined())
            if RecorderLog.isDebug { printError(outcome.details.map { $0 + "\n" }.joined()) }
            return 0
        } catch {
            await run.cancel()
            printError("Error: \(ErrorDetail(error).text)\n")
            return recordingEndedWithErrorExitCode
        }
    }

    static let prompt = "Point each camera at a screen. If a camera faces you instead, hold a sheet of white paper in front of it. Then press Return."

    /// Ctrl-C, SIGTERM or SIGHUP while the run's recording runs, waiting for Return or flashing: the recording stops and its
    /// folder goes as at the run's end, then the process exits 130.
    private func endOnInterrupt(_ run: CalibrationRun) {
        for signalNumber in [SIGINT, SIGTERM, SIGHUP] {
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler {
                Task { @MainActor in
                    await run.cancel()
                    if let line = run.keptFolderLine { printError(line + "\n") }
                    exit(Self.interruptedExitCode)
                }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    /// 128 + SIGINT, as a shell reports a command ended by Ctrl-C.
    static let interruptedExitCode: Int32 = 130
}

private func printError(_ text: String) {
    StandardErrorWriter.shared.write(text)
}
