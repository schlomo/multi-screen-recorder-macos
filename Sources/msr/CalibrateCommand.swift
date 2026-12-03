import AppKit
import ArgumentParser
import Foundation
import RecorderCore
import RecorderLogic

extension CommandLineInterface {
    struct Calibrate: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Measure how late each camera's picture and each microphone's sound come, so recordings are lip-synced.",
            discussion: "Runs the ready check and asks you to turn every camera so it can see a screen and press Return; a laptop's own "
                + "camera sees the screen's reflection, brightness up, a sheet of paper in front of you. Then the screens flash "
                + "white for about 20 seconds, with a calibration tone from the speaker each time, while it records into a throwaway folder. "
                + "It prints a table of each camera, audio input and the system audio with its delay, how many signals agreed and the result. "
                + "What it measured goes into the calibration file beside the settings. A camera without a value is recorded as it comes. "
                + "Exits 0 when every camera was measured, 1 when not ready, 3 when a camera was not measured or the run failed.")

        @OptionGroup var flags: SettingsFlags

        @Flag(help: "Start at once, without asking: for a fixed setup whose cameras see a screen.")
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
        do {
            _ = try CalibrationFile(homeFolder: home).load()
        } catch {
            printError("Error: \(error.description)\n")
            return recordingEndedWithErrorExitCode
        }
        if !command.unattended {
            printError("Turn each camera so it can see a screen (a laptop's own camera: brightness up, a sheet of paper in front of you), then press Return.\n")
            _ = await Task.detached { readLine() }.value
        }
        printError("Calibrating…\n")
        do {
            let outcome = try await CalibrationRun { printError($0 + "\n") }
                .run(settings: settings, homeFolder: home, readyCheckFacts: facts)
            try CalibrationFile(homeFolder: home).save(merging: outcome.calibration)
            printError(CalibrationResultRow.text(outcome.rows) + outcome.errors.map { $0 + "\n" }.joined())
            return outcome.everyCameraMeasured ? 0 : recordingEndedWithErrorExitCode
        } catch {
            printError("Error: \(ErrorDetail(error).text)\n")
            return recordingEndedWithErrorExitCode
        }
    }
}

private func printError(_ text: String) {
    StandardErrorWriter.shared.write(text)
}
