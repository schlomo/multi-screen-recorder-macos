import AppKit
import Foundation
import RecorderCore
import RecorderLogic
import Testing
@testable import msr

/// The start window's model with stand-in probes: what happens on device
/// changes, with a menu that holds the window's content still while it is open.
@MainActor
@Suite final class StartModelTests {
    /// Counts the ready checks the stand-in probes were run for.
    final class Probed: @unchecked Sendable {
        private let lock = NSLock()
        private var proofs: [ScreenRecordingProof] = []
        var checks: Int { lock.withLock { proofs.count } }
        var proofsRun: [ScreenRecordingProof] { lock.withLock { proofs } }
        func ran(_ proof: ScreenRecordingProof) { lock.withLock { proofs.append(proof) } }
    }

    private static let settleTime = Duration.milliseconds(30)
    /// Long enough for a notice's settle time and the check after it.
    private static let settled = 0.15

    /// Stands in for the main run loop's default mode: while a menu is open
    /// an action waits, and runs when it closes. That the real hold works is
    /// tested in `MainRunLoopTests`.
    @MainActor final class Menu {
        var isOpen = false
        private var waiting: [@MainActor () -> Void] = []

        func whenContentMayChange(_ action: @escaping @MainActor () -> Void) {
            if isOpen { waiting.append(action) } else { action() }
        }

        func close() {
            isOpen = false
            let actions = waiting
            waiting = []
            actions.forEach { $0() }
        }
    }

    private let home: URL
    private let probed = Probed()
    private let menu = Menu()
    private let signals = StandInSignals()
    private let waitLimit = StandInWaitLimit()
    private let recordings = StandInRecordings()

    init() {
        home = FileManager.default.temporaryDirectory.appending(path: "StartModel-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    deinit {
        try? FileManager.default.removeItem(at: home)
    }

    private func makeModel(settleTime: Duration = settleTime, cameras: [CameraInfo] = []) -> StartModel {
        let probed = probed
        let probes = ReadyCheckProbes(
            screenRecording: { proof in probed.ran(proof); return .granted },
            microphonePermission: { true },
            screens: { .success(DesignExample.screens) },
            audioInputs: { .success(DesignExample.audioInputs) },
            outputFolder: { _ in .usable(.bytes(100_000_000_000)) },
            cameras: { cameras },
            cameraPermission: { true })
        let menu = menu
        let recordings = recordings
        return StartModel(
            homeFolder: home, probes: probes, settleTime: settleTime,
            whenContentMayChange: { menu.whenContentMayChange($0) },
            calibrationParts: CalibrationRun.Parts(
                recorder: { _, _, _, _ in recordings.start }, signals: signals.run, waitLimit: waitLimit.wait))
    }

    /// Lets the tasks of the model run, `seconds` long.
    private func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Waits until `condition` holds, at most 3 s.
    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<600 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    /// macOS's prompts come when the app starts and at "Check again", never at Start (D46).
    @Test func theStartAndCheckAgainCaptureAFrameAndDeviceChangesDoNot() async {
        let model = makeModel()
        model.load()
        await waitUntil { model.readyCheck != nil }
        model.checkAgain()
        await waitUntil { probed.checks == 2 }
        model.devicesChanged()
        await waitUntil { probed.checks == 3 }
        model.change { $0.systemAudio.toggle() }
        await waitUntil { probed.checks == 4 }
        #expect(probed.proofsRun == [.captureOneFrame, .captureOneFrame, .listScreens, .listScreens])
    }

    @Test func aBurstOfDeviceChangesGivesOneCheck() async {
        let model = makeModel()
        for _ in 0..<5 { model.devicesChanged() }
        await waitUntil { model.readyCheck != nil }
        await wait(Self.settled)
        #expect(probed.checks == 1)
    }

    @Test func aBurstSpreadOverSeveralNoticesWithinTheSettleTimeGivesOneCheck() async {
        let model = makeModel(settleTime: .milliseconds(100))
        for _ in 0..<4 {
            model.devicesChanged()
            await wait(0.01)
        }
        await waitUntil { model.readyCheck != nil }
        await wait(Self.settled)
        #expect(probed.checks == 1)
    }

    @Test func noticesFarApartEachGiveACheck() async {
        let model = makeModel()
        model.devicesChanged()
        await waitUntil { probed.checks == 1 }
        await wait(Self.settled)
        model.devicesChanged()
        await waitUntil { probed.checks == 2 }
        await wait(Self.settled)
        #expect(probed.checks == 2)
    }

    @Test func nothingIsAppliedWhileAMenuIsOpen() async {
        let model = makeModel()
        menu.isOpen = true
        model.devicesChanged()
        await wait(Self.settled * 2)
        #expect(probed.checks == 0)
        #expect(model.whatWillBeRecorded == nil)
        #expect(model.readyCheck == nil)
        menu.close()
        await waitUntil { model.readyCheck != nil }
        #expect(probed.checks == 1)
        #expect(model.whatWillBeRecorded?.total != nil)
    }

    @Test func aCheckStartedBeforeTheMenuOpenedShowsItsResultOnlyAfterItCloses() async {
        let model = makeModel()
        model.load()
        menu.isOpen = true
        await waitUntil { probed.checks == 1 }
        await wait(Self.settled)
        #expect(model.readyCheck == nil)
        #expect(model.isChecking)
        menu.close()
        await waitUntil { model.readyCheck != nil }
        #expect(model.readyCheck != nil)
        #expect(!model.isChecking)
    }

    /// Copilot's finding on PR #1: a refresh queued for the window outlived a
    /// newer device notice, so the devices were read once too early and once
    /// more after they settled.
    @Test func aRefreshQueuedUnderAMenuIsOvertakenByANewerNotice() async {
        let model = makeModel()
        menu.isOpen = true
        model.devicesChanged()
        await wait(Self.settled)
        model.devicesChanged()
        await wait(Self.settled)
        menu.close()
        await waitUntil { model.readyCheck != nil }
        await wait(Self.settled)
        #expect(probed.checks == 1)
    }

    @Test func aChangedChoiceIsSavedAndChecked() async {
        let model = makeModel()
        model.change { $0.auto = false }
        await waitUntil { model.readyCheck != nil }
        #expect(probed.checks == 1)
        #expect(SettingsFile.standard(homeFolder: home).load().settings.auto == false)
        #expect(model.saveError == nil)
    }

    @Test func nothingIsWrittenUntilAChoiceChanges() async {
        let model = makeModel()
        model.load()
        await waitUntil { model.readyCheck != nil }
        #expect(!FileManager.default.fileExists(atPath: SettingsFile.standard(homeFolder: home).url.path(percentEncoded: false)))
    }

    @Test func aSettingsFileThatCannotBeUsedIsNotRefusedAndIsSetAside() async throws {
        let file = SettingsFile.standard(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: file.url)
        let model = makeModel()
        model.load()
        await waitUntil { model.readyCheck != nil }
        #expect(model.settings == .defaults)
        #expect(model.readyCheck != nil)
        let aside = try #require(FileManager.default.contentsOfDirectory(at: file.url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("settings.json.set-aside-") })
        #expect(try String(contentsOf: aside, encoding: .utf8) == "garbage")
        #expect(model.fileNotes.count == 1)
        #expect(model.fileNotes.first?.contains("was set aside as") == true)
    }

    @Test func aSettingsKeyNotUnderstoodIsNotInTheStartAlert() async throws {
        let file = SettingsFile.standard(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"agc": true}"#.utf8).write(to: file.url)
        let model = makeModel()
        model.load()
        await waitUntil { model.readyCheck != nil }
        #expect(model.fileNotes.isEmpty)
    }

    @Test func aDamagedCalibrationEntryIsNamedInTheCalibrationDetailsAndTheRestIsKept() async throws {
        let file = CalibrationFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"microphones": [{"uid": "R", "name": "Razer", "audioInputDelay": 2, "measured": "d"}]}"#.utf8).write(to: file.url)
        let model = makeModel()
        model.load()
        await waitUntil { model.readyCheck != nil }
        #expect(model.calibrationDetails.contains("Calibration of Razer dropped"))
        #expect(model.fileNotes.count == 2)
        #expect(model.fileNotes.first?.contains("Calibration of Razer dropped") == true)
        #expect(model.fileNotes.last?.contains("as it was is kept as") == true)
    }

    @Test func aSaveThatFailsIsSaidAndTheChoiceStillApplies() async throws {
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try Data().write(to: home.appending(path: "Library"))
        let model = makeModel()
        model.change { $0.systemAudio = false }
        #expect(model.saveError?.contains("cannot be written") == true)
        #expect(model.settings.systemAudio == false)
    }
    // MARK: While recording (D45)

    @Test func whileRecordingNoDeviceChangeOrActivationRunsTheReadyCheck() async {
        let model = makeModel()
        model.checkAgain()
        await waitUntil { model.readyCheck != nil }
        let before = probed.checks
        model.recordingStarted()
        model.devicesChanged()
        model.appBecameActive()
        model.checkAgain()
        await wait(Self.settled)
        #expect(probed.checks == before)
        #expect(model.isRecording)
    }

    @Test func aRefreshQueuedBeforeTheStartDoesNothingOnceRecording() async {
        let model = makeModel()
        model.devicesChanged()
        model.recordingStarted()
        await wait(Self.settled)
        #expect(probed.checks == 0)
    }

    @Test func startIsPossibleOnlyWhenTheReadyCheckPasses() async {
        let model = makeModel()
        #expect(!model.canStart)
        model.checkAgain()
        await waitUntil { model.readyCheck != nil }
        #expect(model.canStart)
        model.recordingStarted()
        #expect(!model.canStart)
    }

    /// The calibration button shows while a camera, an audio input or the system audio is recorded: neutral on basic
    /// sync, the mouse-over says basic sync is on and each source's level; green once every source is on full calibration.
    @Test func theCalibrationButtonShowsTheRecordedSourcesCalibration() async throws {
        let camera = CameraInfo(uniqueID: "Osmo", name: "Osmo Pocket 4", isDefault: true, isVirtual: false, formats: [
            CameraFormat(size: FrameSize(width: 1920, height: 1080), maxFramesPerSecond: 30),
        ])
        let audioOnly = makeModel()
        audioOnly.load()
        await waitUntil { audioOnly.readyCheck != nil }
        #expect(audioOnly.calibrationSummary == .basic)
        #expect(audioOnly.calibrationDetails.hasPrefix(
            "Basic sync is on. Full calibration lines up audio and video for optimum lip sync.\n\n"))
        #expect(audioOnly.calibrationDetails.contains("Audio 0 - System: basic sync"))

        let model = makeModel(cameras: [camera])
        model.load()
        await waitUntil { model.readyCheck != nil }
        #expect(model.calibrationSummary == .basic)
        #expect(model.calibrationDetails.contains("Camera 1 - Osmo Pocket 4: basic sync"))

        let format = try #require(model.whatWillBeRecorded?.cameras.first?.format)
        try CalibrationFile(homeFolder: home).save(merging: Calibration(
            cameras: [.init(uniqueID: "Osmo", name: "Osmo Pocket 4", format: format.description, pictureDelay: 0.183, measured: "2026-12-02")]))
        model.load()
        await waitUntil { model.readyCheck != nil }
        #expect(model.calibrationSummary == .partlyFull)
        #expect(model.calibrationDetails.contains("Camera 1 - Osmo Pocket 4: full, 183 ms\n"))
        #expect(model.calibrationDetails.hasSuffix("\nMeasured 2026-12-02."))

        try CalibrationFile(homeFolder: home).save(merging: Calibration(
            microphones: [.init(uid: "BuiltInMicrophoneDevice", name: "MacBook Pro Microphone", audioInputDelay: 0.01, measured: "2026-12-03"),
                          .init(uid: "RODE", name: "RØDE Wireless GO II RX", audioInputDelay: 0.02, measured: "2026-12-03")],
            systemAudio: .init(delay: 0, measured: "2026-12-03")))
        model.load()
        await waitUntil { model.readyCheck != nil }
        #expect(model.calibrationSummary == .full)
    }

    /// A ready model whose calibration wizard just opened.
    private func openedCalibration() async throws -> StartModel {
        let model = makeModel()
        model.checkAgain()
        await waitUntil { model.readyCheck != nil }
        model.openCalibration { _, _ in }
        try #require(model.isCalibrating)
        return model
    }

    /// Opening the wizard starts the calibration run's recording; closing it stops the recording and deletes the
    /// folder, and the ready check runs again.
    @Test func theWizardsRunRecordsFromItsOpeningToItsClosing() async throws {
        let model = try await openedCalibration()
        let folder = try #require(recordings.newest?.folder)
        #expect(FileManager.default.fileExists(atPath: folder.path))
        #expect(!model.canStart)
        let checks = probed.checks
        await model.closeCalibration()
        #expect(!model.isCalibrating)
        #expect(recordings.newest?.stops == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        await waitUntil { probed.checks > checks }
        #expect(probed.checks > checks)
    }

    @Test func calibrateShowsTheResultAndSavesTheCalibrationFile() async throws {
        let model = try await openedCalibration()
        recordings.newest?.commonStartPassed = true
        signals.ends = true
        await model.calibrate()
        #expect(model.calibrationResult == CalibrationWizardResult())
        #expect(!model.isCalibrating && !model.isMeasuring)
        #expect(FileManager.default.fileExists(atPath: CalibrationFile(homeFolder: home).url.path))
    }

    /// Quitting the app with the wizard open ends its run first: its folder holds the whole preview's recording.
    @Test func quittingWithTheWizardOpenDeletesTheRunsFolder() async throws {
        #expect(makeModel().quitting() == nil)
        let model = try await openedCalibration()
        let folder = try #require(recordings.newest?.folder)
        await model.quitting()?.value
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(!model.isCalibrating)
    }

    /// Quitting the app: its delegate waits for the wizard's run to end before it lets the app end.
    @Test func theAppsQuitWaitsForTheWizardsRunToEnd() async throws {
        let model = try await openedCalibration()
        let folder = try #require(recordings.newest?.folder)
        var replies: [Bool] = []
        let delegate = AppDelegate(model: model, replyToTerminate: { replies.append($0) })
        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateLater)
        await waitUntil { !replies.isEmpty }
        #expect(replies == [true])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// Closing the wizard while it calibrates shows no result: the run was cancelled.
    @Test func closingTheWizardWhileItCalibratesShowsNoResult() async throws {
        let model = try await openedCalibration()
        recordings.newest?.commonStartPassed = true
        let calibrating = Task { await model.calibrate() }
        await waitUntil { signals.began }
        await model.closeCalibration()
        await calibrating.value
        #expect(model.calibrationResult == nil)
    }

    /// Closing the wizard in the last moment, as the run ends after its measurement: nothing is saved.
    @Test func closingTheWizardAsTheRunEndsSavesNothing() async throws {
        let model = try await openedCalibration()
        let recording = try #require(recordings.newest)
        recording.onStop = { if recording.stops == 2 { recording.holdsStop = true } }
        recording.commonStartPassed = true
        signals.ends = true
        let calibrating = Task { await model.calibrate() }
        await waitUntil { recording.stops == 2 }
        try #require(recording.stops == 2)
        let closing = Task { await model.closeCalibration() }
        try await Task.sleep(for: .milliseconds(50))
        recording.holdsStop = false
        await closing.value
        await calibrating.value
        #expect(!FileManager.default.fileExists(atPath: CalibrationFile(homeFolder: home).url.path))
        #expect(model.calibrationResult == nil)
    }

    @Test func aPreviewThatRanItsLimitSaysSoInTheWizard() async throws {
        let model = try await openedCalibration()
        waitLimit.isReached = true
        await waitUntil { model.calibrationResult != nil }
        #expect(model.calibrationResult?.lines == ["The preview stopped after 10 minutes. Close and open Full calibration again to continue."])
        #expect(!model.isCalibrating)
        await model.calibrate()
        #expect(model.calibrationResult?.lines == ["The calibration run has ended. Close and open Full calibration again."])
    }

    @Test func theWizardOpensOnlyWhenReady() {
        let model = makeModel()
        model.openCalibration { _, _ in }
        #expect(model.calibrationResult?.lines == [StartModel.notReadyLine])
        #expect(recordings.started == 0)
    }
}

/// The screens and audio inputs of the examples in docs/design/recorder.md.
enum DesignExample {
    static let screens = [
        ScreenInfo(name: "Built-in Retina Display", pixelSize: FrameSize(width: 3456, height: 2234), pointSize: FrameSize(width: 1728, height: 1117), isMain: true, originX: 0, originY: 0),
    ]
    static let audioInputs = [AudioInputInfo(name: "MacBook Pro Microphone", channelCount: 1, isDefault: true)]
}
