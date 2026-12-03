import Foundation
import RecorderCore
import RecorderLogic

/// What a calibration run uses of its recording: the `Recorder`; a stand-in in tests.
@MainActor
protocol CalibrationRecording: AnyObject {
    var folder: URL { get }
    var commonStartPassed: Bool { get }
    var elapsedSeconds: Double { get }
    var cameras: [CameraTracker.Source] { get }
    var audioSources: [AudioTracker.Source] { get }
    var cameraFileFormats: [String: CameraFormat] { get }
    func seconds(sinceStartOfHost host: UInt64) -> Double
    func stop() async -> RecordingSummary
}

extension Recorder: CalibrationRecording {}

/// One calibration run (D94), for `msr calibrate` and the app's wizard, which keeps rolling from the preview into the
/// calibration: `start` starts the recorder recording the settings' sources into a throwaway folder without calibration,
/// its cameras' frames going to the wizard's camera preview and its orientation check turning a camera there;
/// `measure` then flashes every screen, with a calibration tone from the speaker each time, on the running recording,
/// stops it and measures its files from the countdown on. The delays found are for the caller to merge into the
/// calibration file. The run ends with `measure` or `cancel`, which stop the recording and delete the folder, unless
/// `keepsFolder`.
@MainActor
final class CalibrationRun: RecorderObserver {
    /// What the screens say below the countdown.
    static let message = "Please stay quiet.\nKeep the cameras pointed at the screens."
    /// Seconds from the black screens to the first flash, so the cameras' exposure settles on them.
    static let lead = 2.0

    /// Starts the run's recording into the throwaway folder, with this run as its observer.
    typealias StartRecording = @MainActor (_ folder: URL, _ observer: any RecorderObserver) throws -> any CalibrationRecording
    /// Shows the signals, the first flash `lead` seconds after the screens went black.
    typealias Signals = @MainActor (_ lead: Double) async throws -> CalibrationSignals.Times

    private let tell: @MainActor (String) -> Void
    private let keepsFolder: Bool
    private let signals: Signals
    private let measuring: @MainActor () -> Void
    /// The throwaway folder, from `start` on.
    private(set) var folder: URL?
    /// The run's folder when it was kept (`keepsFolder`), once the run ended.
    private(set) var keptFolder: URL?
    private var recording: (any CalibrationRecording)?
    private var measurement: Task<CalibrationOutcome, any Error>?
    private var ending: Task<Void, Never>?

    /// `tell` gets the run's problems and failures as lines, for standard error or the wizard; the recorder's other event lines are not told.
    /// `keepsFolder`: the throwaway folder is not deleted, with `msr --debug`.
    /// `measuring` is called once the recording has stopped and its files are read for the delays.
    init(
        keepsFolder: Bool = false, signals: @escaping Signals = CalibrationRun.flash,
        measuring: @escaping @MainActor () -> Void = {}, tell: @escaping @MainActor (String) -> Void
    ) {
        self.keepsFolder = keepsFolder
        self.signals = signals
        self.measuring = measuring
        self.tell = tell
    }

    /// The recorder of a calibration run: the settings' sources without calibration, its cameras' frames to `cameraPreview`.
    static func recorder(
        settings: Settings, homeFolder: URL, readyCheckFacts: ReadyCheckFacts, cameraPreview: Recorder.CameraPreview? = nil
    ) -> StartRecording {
        { folder, observer in
            var settings = settings
            settings.outputFolder = folder.path(percentEncoded: false)
            return try Recorder(
                settings: settings, homeFolder: homeFolder, app: "Multi Screen Recorder \(runningVersion) calibration",
                readyCheckFacts: readyCheckFacts, observer: observer, calibration: Calibration(), cameraPreview: cameraPreview)
        }
    }

    /// Refused while the screen is locked.
    static func flash(lead: Double) async throws -> CalibrationSignals.Times {
        guard !CalibrationSignals.screenIsLocked else { throw ScreenLocked() }
        return try await CalibrationSignals(message: message).run(lead: lead)
    }

    /// Starts the run's recording; one that cannot start leaves no folder.
    func start(_ startRecording: StartRecording) throws {
        precondition(recording == nil, "a calibration run starts once")
        let scratch = FileManager.default.temporaryDirectory.appending(path: "msr-calibration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        do {
            recording = try startRecording(scratch, self)
        } catch {
            removeFolder(scratch)
            throw error
        }
        folder = scratch
    }

    /// Once the common start has passed (so the files have started), the screens go black, counting down, and flash;
    /// then the recording stops and its files are measured from the countdown on.
    /// Ends the run, also when it fails or is cancelled.
    func measure() async throws -> CalibrationOutcome {
        guard let recording, measurement == nil, ending == nil else { preconditionFailure("a calibration run measures once, while its recording runs") }
        let measurement = Task { try await signalAndMeasure(recording) }
        self.measurement = measurement
        do {
            let outcome = try await measurement.value
            await end()
            return outcome
        } catch {
            await end()
            throw error
        }
    }

    private func signalAndMeasure(_ recording: any CalibrationRecording) async throws -> CalibrationOutcome {
        while !recording.commonStartPassed { try await Task.sleep(for: .milliseconds(100)) }
        let countdown = recording.elapsedSeconds
        let times = try await signals(Self.lead)
        try await Task.sleep(for: .seconds(1))
        let summary = await recording.stop()
        measuring()
        return await CalibrationMeasurement.measure(
            folder: recording.folder, manifest: summary.manifest, cameras: recording.cameras, audioSources: recording.audioSources,
            flashes: times.flashes.map(recording.seconds(sinceStartOfHost:)),
            tones: times.tones.map(recording.seconds(sinceStartOfHost:)),
            from: countdown, formats: recording.cameraFileFormats, day: Date.now.formatted(.iso8601.year().month().day()))
    }

    /// Closing the wizard: the countdown and the flashes end at once, the recording stops and the folder is deleted.
    /// A measurement of files already under way finishes first. Returns once the run has ended.
    func cancel() async {
        measurement?.cancel()
        _ = try? await measurement?.value
        await end()
    }

    /// Stops the recording, if it still runs, and deletes the folder or keeps it; once, whoever asks first.
    private func end() async {
        if ending == nil, let folder {
            let recording = recording
            ending = Task {
                _ = await recording?.stop()
                if keepsFolder {
                    keptFolder = folder
                } else {
                    removeFolder(folder)
                }
            }
        }
        await ending?.value
    }

    private func removeFolder(_ folder: URL) {
        do { try FileManager.default.removeItem(at: folder) } catch { tell("The calibration run's folder is left at \(folder.path): \(ErrorDetail(error).text)") }
    }

    /// Where the kept folder is, for standard error or below the wizard's result; nil when none was kept.
    var keptFolderLine: String? {
        keptFolder.map { "The calibration run's recording is kept at \($0.path(percentEncoded: false))" }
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
