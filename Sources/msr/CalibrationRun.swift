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
/// calibration file. The run ends with `measure` or `cancel`, or by itself (`Stopped`): the wait for its signals, at
/// `msr calibrate`'s prompt or in the wizard's camera preview, ran `RecorderValues.calibrationWaitLimit`, or the disk is
/// low on space. Its end stops the recording and deletes the
/// folder, unless `keepsFolder`.
@MainActor
final class CalibrationRun: RecorderObserver {
    /// What the screens say below the countdown.
    static let message = "Please stay quiet.\nKeep still, and keep the cameras still."
    /// Seconds from the black screens to the first flash, so the cameras' exposure settles on them.
    static let lead = 2.0
    /// Seconds the recording runs on after the run's last flash, so its frames and calibration tones reach the files.
    static let afterTheLastFlash = Duration.seconds(1)

    /// Starts the run's recording into the throwaway folder, with this run as its observer.
    typealias StartRecording = @MainActor (_ folder: URL, _ observer: any RecorderObserver) throws -> any CalibrationRecording
    /// Shows the signals, the first flash `lead` seconds after the screens went black.
    typealias Signals = @MainActor (_ lead: Double) async throws -> CalibrationSignals.Times
    /// Returns once the wait for the signals has run as long as it may; thrown out of when the signals start or the run ends.
    typealias WaitLimit = @MainActor () async throws -> Void

    /// What the wizard's runs are made of: the real recorder, signals and wait limit (`system`), or stand-ins in tests.
    struct Parts {
        var recorder: @MainActor (Settings, URL, ReadyCheckFacts, Recorder.CameraFrameTap?) -> StartRecording
        var signals: Signals
        var waitLimit: WaitLimit

        static var system: Parts {
            Parts(recorder: CalibrationRun.recorder, signals: CalibrationRun.flash, waitLimit: CalibrationRun.waitLimitReached)
        }
    }

    /// Why a run ended by itself, before its result.
    enum Stopped: Error, Equatable {
        /// The wait for its signals ran `RecorderValues.calibrationWaitLimit`.
        case waitLimit
        /// The disk is low on space (the low disk warning threshold).
        case lowDiskSpace

        /// What the run says; `waitLimit` is the sentence telling that the wait ran its limit, where the person waited,
        /// `again` the one telling how to start another run.
        func text(waitLimit: String, again: String) -> String {
            switch self {
            case .waitLimit: "\(waitLimit) \(again) to continue."
            case .lowDiskSpace: "Low disk space: the calibration run stopped. Free up disk space. \(again) to continue."
            }
        }

        /// The wait limit in whole minutes, for those sentences.
        static var waitLimitMinutes: Int { Int(RecorderValues.calibrationWaitLimit.components.seconds / 60) }
    }

    private let tell: @MainActor (String) -> Void
    private let keepsFolder: Bool
    private let signals: Signals
    private let waitLimit: WaitLimit
    private let measuring: @MainActor () -> Void
    private let stoppedByItself: @MainActor (Stopped) -> Void
    /// The throwaway folder, from `start` on.
    private(set) var folder: URL?
    /// The run's folder when it was kept (`keepsFolder`), once the run ended.
    private(set) var keptFolder: URL?
    /// Why the run ended by itself; nil while it runs, and for a run that measured, failed or was cancelled.
    private(set) var stopped: Stopped?
    private var recording: (any CalibrationRecording)?
    private var waitLimitTask: Task<Void, Never>?
    /// `msr calibrate`'s wait for Return, given whether Return came before the run ended.
    private var promptWait: CheckedContinuation<Bool, Never>?
    private var measurement: Task<CalibrationOutcome, any Error>?
    private var ending: Task<Void, Never>?
    /// Set by `cancel`: a run cancelled as it ends after its measurement still gives no outcome.
    private var isCancelled = false

    /// `tell` gets the run's problems and failures as lines, for standard error or the wizard; the recorder's other event lines are not told.
    /// `keepsFolder`: the throwaway folder is not deleted, with `msr --debug`.
    /// `measuring` is called after the last flash, as the recording stops and its files are read for the delays.
    /// `stoppedByItself` is called once a run that ended by itself has ended, its folder deleted or kept.
    init(
        keepsFolder: Bool = false, signals: @escaping Signals = CalibrationRun.flash,
        waitLimit: @escaping WaitLimit = CalibrationRun.waitLimitReached,
        measuring: @escaping @MainActor () -> Void = {}, stoppedByItself: @escaping @MainActor (Stopped) -> Void = { _ in },
        tell: @escaping @MainActor (String) -> Void
    ) {
        self.keepsFolder = keepsFolder
        self.signals = signals
        self.waitLimit = waitLimit
        self.measuring = measuring
        self.stoppedByItself = stoppedByItself
        self.tell = tell
    }

    /// The recorder of a calibration run: the settings' sources without calibration, its cameras' frames to `cameraFrameTap`.
    static func recorder(
        settings: Settings, homeFolder: URL, readyCheckFacts: ReadyCheckFacts, cameraFrameTap: Recorder.CameraFrameTap? = nil
    ) -> StartRecording {
        { folder, observer in
            var settings = settings
            settings.outputFolder = folder.path(percentEncoded: false)
            return try Recorder(
                settings: settings, homeFolder: homeFolder, app: "Multi Screen Recorder \(runningVersion) calibration",
                readyCheckFacts: readyCheckFacts, observer: observer, calibration: Calibration(), cameraFrameTap: cameraFrameTap,
                keepsFrameCaptureTimes: true)
        }
    }

    /// Refused while the screen is locked.
    static func flash(lead: Double) async throws -> CalibrationSignals.Times {
        guard !CalibrationSignals.screenIsLocked else { throw ScreenLocked() }
        return try await CalibrationSignals(message: message).run(lead: lead)
    }

    static func waitLimitReached() async throws {
        try await Task.sleep(for: RecorderValues.calibrationWaitLimit)
    }

    /// Starts the run's recording, and the wait limit; one that cannot start leaves no folder.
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
        waitLimitTask = Task { [waitLimit] in
            do { try await waitLimit() } catch { return }
            self.stop(.waitLimit)
        }
    }

    /// `msr calibrate`'s prompt: `proceed` (Return) is awaited while the recording runs; false when the run ended first.
    func waitAtThePrompt(until proceed: @escaping @Sendable () async -> Void) async -> Bool {
        guard recording != nil, ending == nil else { return false }
        return await withCheckedContinuation { continuation in
            promptWait = continuation
            Task {
                await proceed()
                self.endPromptWait(proceeded: true)
            }
        }
    }

    private func endPromptWait(proceeded: Bool) {
        promptWait?.resume(returning: proceeded)
        promptWait = nil
    }

    /// Once the common start has passed (so the files have started), the screens go black, counting down, and flash;
    /// then the recording stops and its files are measured from the countdown on. Ends the run, also when it fails or
    /// is cancelled; a run that ended already, or was cancelled before its end, throws why (`Stopped`, or
    /// `CancellationError`).
    func measure() async throws -> CalibrationOutcome {
        guard let recording, measurement == nil else { preconditionFailure("a calibration run measures once, after its start") }
        guard ending == nil else { throw stopped ?? CancellationError() }
        waitLimitTask?.cancel()
        let measurement = Task { try await signalAndMeasure(recording) }
        self.measurement = measurement
        do {
            let outcome = try await measurement.value
            await end()
            if isCancelled { throw stopped ?? CancellationError() }
            return outcome
        } catch {
            await end()
            throw stopped ?? error
        }
    }

    /// Cancelled after the last flash, while the recording stops or its files are read, it gives no outcome.
    private func signalAndMeasure(_ recording: any CalibrationRecording) async throws -> CalibrationOutcome {
        while !recording.commonStartPassed { try await Task.sleep(for: RecorderValues.commonStartPollInterval) }
        let countdown = recording.elapsedSeconds
        let times = try await signals(Self.lead)
        try await Task.sleep(for: Self.afterTheLastFlash)
        measuring()
        let summary = await recording.stop()
        try Task.checkCancellation()
        let outcome = await CalibrationMeasurement.measure(
            folder: recording.folder, manifest: summary.manifest, cameras: recording.cameras, audioSources: recording.audioSources,
            flashes: times.flashes.map(recording.seconds(sinceStartOfHost:)),
            tones: times.tones.map(recording.seconds(sinceStartOfHost:)),
            from: countdown, formats: recording.cameraFileFormats, day: Date.now.formatted(.iso8601.year().month().day()))
        try Task.checkCancellation()
        return outcome
    }

    /// Closing the wizard, Ctrl-C or quitting: the countdown and the flashes end at once, the recording stops and the
    /// folder is deleted. A measurement of files already under way is read to its end, and its outcome dropped.
    /// Returns once the run has ended.
    func cancel() async {
        isCancelled = true
        measurement?.cancel()
        _ = try? await measurement?.value
        await end()
    }

    /// The run ends by itself: the wait limit only before the signals; low disk space at any time.
    private func stop(_ reason: Stopped) {
        guard stopped == nil, ending == nil, reason != .waitLimit || measurement == nil else { return }
        stopped = reason
        Task {
            await cancel()
            stoppedByItself(reason)
        }
    }

    /// Low disk space during the run ends it: a recording only tells it (`Recorder.checkFreeSpace`), but the run's
    /// throwaway recording, of no use to the person, goes to the boot volume's temporary folder, which it must not fill.
    func lowDiskSpace(_ isLow: Bool) {
        if isLow { stop(.lowDiskSpace) }
    }

    /// Stops the recording, if it still runs, and deletes the folder or keeps it; once, whoever asks first.
    private func end() async {
        if ending == nil, let folder {
            waitLimitTask?.cancel()
            endPromptWait(proceeded: false)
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

    /// Where the kept folder is, for standard error; nil when none was kept.
    var keptFolderLine: String? {
        keptFolder.map { "\(Self.keptFolderText) \($0.path(percentEncoded: false))" }
    }

    /// The kept folder's line before its path.
    static let keptFolderText = "The calibration run's recording is kept at"

    func recorder(_ recorder: Recorder, callToAction problem: RecordingProblem) {}
    /// A calibration run shows no start cues: its signals come once the common start has passed.
    func recorderPassedTheCommonStart(_ recorder: Recorder) {}
    func recorder(_ recorder: Recorder, lowDiskSpace: Bool) {
        self.lowDiskSpace(lowDiskSpace)
    }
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
    var errorDescription: String? { "The screen was locked as the flashes were to start: unlock it and calibrate again." }
}
