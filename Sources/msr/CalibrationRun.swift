import Foundation
import RecorderCore
import RecorderLogic

/// One calibration run (D94), for `msr calibrate` and the app's wizard: the
/// recorder records the settings' sources into a throwaway folder without
/// calibration while every screen flashes and the speaker plays a calibration tone; the delays
/// found are merged into the calibration file and the folder is deleted, unless `keepsFolder`.
@MainActor
final class CalibrationRun: RecorderObserver {
    /// What the screens say below the countdown.
    static let message = "Please stay quiet.\nKeep the cameras pointed at the screens."

    private let tell: @MainActor (String) -> Void
    private let keepsFolder: Bool
    private let measuring: @MainActor () -> Void
    /// The run's recording folder when it was kept (`keepsFolder`), once the run began.
    private(set) var keptFolder: URL?

    /// `tell` gets the run's problems and failures as lines, for standard error or the wizard; the recorder's other event lines are not told.
    /// `keepsFolder`: the throwaway recording folder is not deleted, for `msr calibrate --debug`.
    /// `measuring` is called once the recording has stopped and its files are read for the delays.
    init(keepsFolder: Bool = false, measuring: @escaping @MainActor () -> Void = {}, tell: @escaping @MainActor (String) -> Void) {
        self.keepsFolder = keepsFolder
        self.measuring = measuring
        self.tell = tell
    }

    /// Seconds from the black screens to the first flash, so the cameras' exposure settles on them.
    static let lead = 2.0

    func run(settings: Settings, homeFolder: URL, readyCheckFacts: ReadyCheckFacts) async throws -> CalibrationOutcome {
        guard !CalibrationSignals.screenIsLocked else { throw ScreenLocked() }
        let scratch = FileManager.default.temporaryDirectory.appending(path: "msr-calibration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer {
            if keepsFolder {
                keptFolder = scratch
            } else {
                do { try FileManager.default.removeItem(at: scratch) } catch { tell("The calibration run's folder is left at \(scratch.path): \(ErrorDetail(error).text)") }
            }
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
        measuring()
        return await CalibrationMeasurement.measure(
            folder: recorder.folder, manifest: summary.manifest, cameras: recorder.cameras, audioSources: recorder.audioSources,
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
        CalibrationLines.told(problem: problem, ofAnEvent: ofAnEvent).map(tell)
    }
    /// A failure's line is told, as the problems of the failures are not (`ofAnEvent`); the other event lines are not.
    func recorder(_ recorder: Recorder, eventLine: String, isFailure: Bool) {
        CalibrationLines.told(eventLine: eventLine, isFailure: isFailure).map(tell)
    }
}

/// No window shows over the lock screen, so no camera would see a flash.
struct ScreenLocked: LocalizedError {
    var errorDescription: String? { "The screen is locked: unlock it to calibrate." }
}
