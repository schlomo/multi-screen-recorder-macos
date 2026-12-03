import Foundation
import RecorderCore
import RecorderLogic

/// One calibration run (D94), for `msr calibrate` and the app's wizard: the
/// recorder records the settings' sources into a throwaway folder without
/// calibration while every screen flashes and the speaker plays a calibration tone; the delays
/// found are merged into the calibration file and the folder is deleted.
@MainActor
final class CalibrationRun: RecorderObserver {
    /// What the screens say below the countdown.
    static let message = "Please stay quiet.\nKeep the cameras pointed at the screens."

    private let tell: @MainActor (String) -> Void

    /// `tell` gets the run's problems and events as lines, for standard error or the wizard.
    init(tell: @escaping @MainActor (String) -> Void) {
        self.tell = tell
    }

    /// Seconds from the black screens to the first flash, so the cameras' exposure settles on them.
    static let lead = 2.0

    func run(settings: Settings, homeFolder: URL, readyCheckFacts: ReadyCheckFacts) async throws -> CalibrationOutcome {
        guard !CalibrationSignals.screenIsLocked else { throw ScreenLocked() }
        let scratch = FileManager.default.temporaryDirectory.appending(path: "msr-calibration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: scratch) } catch { tell("The calibration run's folder is left at \(scratch.path): \(ErrorDetail(error).text)") }
        }
        var settings = settings
        settings.outputFolder = scratch.path(percentEncoded: false)
        let recorder = try Recorder(
            settings: settings, homeFolder: homeFolder, app: "Multi Screen Recorder \(runningVersion) calibration",
            readyCheckFacts: readyCheckFacts, observer: self, calibration: Calibration())
        let times: CalibrationSignals.Times
        do {
            // The screens go black, counting down, once the files have started: by the common start's maximum at the latest.
            while !recorder.commonStartPassed { try await Task.sleep(for: .milliseconds(100)) }
            times = try await CalibrationSignals(message: Self.message).run(lead: Self.lead)
            try await Task.sleep(for: .seconds(1))
        } catch {
            _ = await recorder.stop()
            throw error
        }
        let summary = await recorder.stop()
        return try await CalibrationMeasurement.measure(
            folder: recorder.folder, manifest: summary.manifest,
            flashes: times.flashes.map(recorder.seconds(sinceStartOfHost:)),
            tones: times.tones.map(recorder.seconds(sinceStartOfHost:)),
            formats: recorder.cameraFileFormats, day: Date.now.formatted(.iso8601.year().month().day()))
    }

    func recorder(_ recorder: Recorder, callToAction problem: RecordingProblem) {}
    /// A calibration run shows no start cues: its signals come once the common start has passed.
    func recorderPassedTheCommonStart(_ recorder: Recorder) {}
    func recorder(_ recorder: Recorder, lowDiskSpace: Bool) {}
    func recorder(_ recorder: Recorder, screenShowsAnotherScreensPicture screen: String) {}
    func recorder(_ recorder: Recorder, problem: RecordingProblem, ofAnEvent: Bool) {
        if !ofAnEvent { tell(problem.problem) }
    }
    func recorder(_ recorder: Recorder, eventLine: String, isFailure: Bool) {
        if isFailure { tell(eventLine) }
    }
}

/// No window shows over the lock screen, so no camera would see a flash.
struct ScreenLocked: LocalizedError {
    var errorDescription: String? { "The screen is locked: unlock it to calibrate." }
}

extension CalibrationOutcome {
    /// The run's result for people: each value measured, then what was not.
    var text: String {
        let needed = "fewer than \(CalibrationAnalysis.signalsNeeded) of"
        var lines = calibration.cameras.map {
            "\($0.name): picture \(ms($0.pictureDelay)) ms late, \(flashesAgreeing[$0.uniqueID] ?? 0) of \(flashesShown) flashes agree"
        } + calibration.microphones.map {
            "\($0.name): sound \(ms($0.audioInputDelay)) ms late, \(tonesAgreeing[$0.uid] ?? 0) of \(tonesAimed) calibration tones agree"
        }
        if !camerasNotMeasured.isEmpty {
            let range = Calibration.pictureDelays
            lines.append("Not measured, \(needed) \(flashesShown) flashes agree within a frame, or not \(ms(range.lowerBound)) to \(ms(range.upperBound)) ms after them: \(list(camerasNotMeasured)). Point it at a screen and calibrate again.")
        }
        if !microphonesNotMeasured.isEmpty {
            let range = Calibration.audioInputDelays
            lines.append(tonesPlayed
                ? "Not measured, \(needed) \(tonesAimed) calibration tones agree within a frame, or not \(ms(range.lowerBound)) to \(ms(range.upperBound)) ms after them: \(list(microphonesNotMeasured))."
                : "Not measured, no calibration tone is played on a speaker that is not built in or wired: \(microphonesNotMeasured.map(\.name).joined(separator: ", ")).")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }

    /// "OsmoPocket4P (4 agree at 212 ms), Logitech BRIO (none found)".
    private func list(_ sources: [NotMeasured]) -> String {
        sources.map { source in
            let best = source.best.map { "\($0.agreeing) \($0.agreeing == 1 ? "agrees" : "agree") at \(ms($0.delay)) ms" } ?? "none found"
            return "\(source.name) (\(best))"
        }.joined(separator: ", ")
    }
}
