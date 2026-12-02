import Foundation
import RecorderCore
import RecorderLogic

/// One calibration run (D94), for `msr calibrate` and the app's wizard: the
/// recorder records the settings' sources into a throwaway folder without
/// calibration while every screen flashes and the speaker plays a calibration tone; the delays
/// found are merged into the calibration file and the folder is deleted.
@MainActor
final class CalibrationRun: RecorderObserver {
    /// What the screens say during the run.
    static let message = "Calibrating: keep quiet, and keep every camera pointed at a screen. About 20 seconds."
    /// How long the sources get to start before the first flash: past the common start's minimum.
    static let startTime = RecorderValues.commonStartMinimum + .seconds(1)

    private let tell: @MainActor (String) -> Void

    /// `tell` gets the run's problems and events as lines, for standard error or the wizard.
    init(tell: @escaping @MainActor (String) -> Void) {
        self.tell = tell
    }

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
            try await Task.sleep(for: Self.startTime)
            times = try await CalibrationSignals(message: Self.message, withTones: true).run()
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
        var lines = calibration.cameras.map { "\($0.name): picture \(Int(($0.pictureDelay * 1000).rounded())) ms late" }
            + calibration.microphones.map { "\($0.name): sound \(Int(($0.audioInputDelay * 1000).rounded())) ms late" }
        if !camerasNotMeasured.isEmpty {
            lines.append("Not measured, saw no flash, or not 0 to \(Int(CalibrationMeasurement.longestPictureDelay * 1000)) ms after it: \(camerasNotMeasured.joined(separator: ", ")). Point it at a screen and calibrate again.")
        }
        if !microphonesNotMeasured.isEmpty {
            lines.append(tonesPlayed
                ? "Not measured, heard no calibration tone: \(microphonesNotMeasured.joined(separator: ", "))."
                : "Not measured, no calibration tone is played on a speaker that is not built in or wired: \(microphonesNotMeasured.joined(separator: ", ")).")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
