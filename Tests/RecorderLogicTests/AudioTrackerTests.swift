import Testing
@testable import RecorderLogic

@Suite struct AudioTrackerTests {
    private let second: Int64 = 1_000_000_000

    private func settings(_ mode: AudioMode, systemAudio: Bool = false) -> Settings {
        var settings = Settings.defaults
        settings.auto = false
        settings.audioMode = mode
        settings.systemAudio = systemAudio
        return settings
    }

    private let builtIn = AudioInputInfo(name: "MacBook Pro Microphone", channelCount: 1, isDefault: true, transport: .builtIn, uid: "BuiltIn")
    private let usb = AudioInputInfo(name: "Razer Seiren V3 Mini", channelCount: 1, isDefault: false, transport: .usb, uid: "Razer")
    private let headset = AudioInputInfo(name: "AirPods", channelCount: 1, isDefault: false, transport: .bluetooth, uid: "AirPods")

    private func names(_ events: [RecordingEvent]) -> [String] {
        events.map { "\($0.event.rawValue)" + ($0.audioSource.map { ": \($0)" } ?? "") }
    }

    @Test func atTheStartTheAudioModesInputsAndTheSystemAudioStartAtOnce() {
        var tracker = AudioTracker(settings: settings(.wired, systemAudio: true))
        let step = tracker.begin(inputs: [builtIn, usb, headset], mainDisplayID: 1, screens: [1], at: 0)
        #expect(step.events.isEmpty)
        #expect(step.actions == [
            .startInput(uid: "BuiltIn", number: 1, name: "MacBook Pro Microphone"),
            .startInput(uid: "Razer", number: 2, name: "Razer Seiren V3 Mini"),
            .startSystemAudio,
        ])
    }

    @Test func theAudioModeNoneRecordsNoInput() {
        var tracker = AudioTracker(settings: settings(.none))
        #expect(tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0) == AudioTracker.Step())
        #expect(tracker.nextDueTime() == nil)
    }

    @Test func anInputThatAppearsStartsAfterTheSettleTime() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: 1, screens: [1], at: 0)
        let appeared = tracker.observe([builtIn, usb], at: 5 * second)
        #expect(names(appeared.events) == ["audio input connected: Razer Seiren V3 Mini"])
        #expect(appeared.actions.isEmpty)
        #expect(tracker.nextDueTime() == 6 * second)
        #expect(tracker.due(at: 6 * second).actions == [.startInput(uid: "Razer", number: 2, name: "Razer Seiren V3 Mini")])
    }

    /// The internal microphone of a laptop whose lid is closed is left out: its file ends with no event and no
    /// problem; with the lid open it joins again after the settle time, as a plugged-in input does.
    @Test func aLidClosedLeavesTheInternalMicrophoneOutAndTheOpenLidBringsItBack() {
        var closed = builtIn
        closed.isLidClosed = true
        #expect(!AudioTracker.records(closed, settings: settings(.wired)))
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        let off = tracker.observe([closed, usb], at: 10 * second)
        #expect(off.events.isEmpty)
        #expect(off.actions == [.stop(.input("BuiltIn"))])
        #expect(tracker.sourcesShown.first { $0.id == .input("BuiltIn") }?.state == .notRecorded)
        let on = tracker.observe([builtIn, usb], at: 20 * second)
        #expect(on.events.isEmpty)
        #expect(tracker.due(at: 21 * second).actions == [.startInput(uid: "BuiltIn", number: 1, name: "MacBook Pro Microphone")])
        var closedAtStart = AudioTracker(settings: settings(.wired))
        #expect(closedAtStart.begin(inputs: [closed], mainDisplayID: 1, screens: [1], at: 0) == AudioTracker.Step())
    }

    @Test func anInputThatDisconnectsEndsItsFileAndAReplugStartsANewOne() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        // The capture sees the unplug first, the device list follows.
        let ended = tracker.captureEnded(.input("Razer"), .disconnected, at: 10 * second)
        #expect(names(ended.events) == ["audio input disconnected: Razer Seiren V3 Mini"])
        let gone = tracker.observe([builtIn], at: 10 * second + 1)
        #expect(gone.events.isEmpty)
        #expect(gone.actions.isEmpty)
        #expect(tracker.due(at: 20 * second).actions.isEmpty)
        #expect(tracker.sourcesShown.first { $0.id == .input("Razer") }?.state == .disconnected)
        let back = tracker.observe([builtIn, usb], at: 27 * second)
        #expect(names(back.events) == ["audio input connected: Razer Seiren V3 Mini"])
        #expect(tracker.due(at: 28 * second).actions == [.startInput(uid: "Razer", number: 2, name: "Razer Seiren V3 Mini")])
    }

    @Test func anInputGoneFromTheListIsStoppedWithItsEvent() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        let gone = tracker.observe([builtIn], at: 3 * second)
        #expect(names(gone.events) == ["audio input disconnected: Razer Seiren V3 Mini"])
        #expect(gone.actions == [.stop(.input("Razer"))])
        // The capture's own end afterwards changes nothing.
        #expect(tracker.captureEnded(.input("Razer"), .disconnected, at: 3 * second) == AudioTracker.Step())
    }

    @Test func theDefaultMicrophoneIsFollowed() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        #expect(tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0).actions
            == [.startInput(uid: "BuiltIn", number: 1, name: "MacBook Pro Microphone")])
        var newBuiltIn = builtIn
        newBuiltIn.isDefault = false
        var newUSB = usb
        newUSB.isDefault = true
        let changed = tracker.observe([newBuiltIn, newUSB], at: 4 * second)
        #expect(names(changed.events) == ["default microphone changed"])
        #expect(changed.events.first?.from == "MacBook Pro Microphone")
        #expect(changed.events.first?.to == "Razer Seiren V3 Mini")
        #expect(changed.actions == [.stop(.input("BuiltIn"))])
        #expect(tracker.due(at: 5 * second).actions == [.startInput(uid: "Razer", number: 2, name: "Razer Seiren V3 Mini")])
    }

    @Test func aFailingCaptureIsAFailureAndStartsAgainWithTheBackOff() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: 1, screens: [1], at: 0)
        let failed = tracker.captureEnded(.input("BuiltIn"), .captureFailed("boom"), at: 2 * second)
        #expect(names(failed.events) == ["audio input failed: MacBook Pro Microphone"])
        #expect(failed.events.first?.error == "boom")
        #expect(failed.events.first?.event.isFailure == true)
        #expect(tracker.nextDueTime() == 3 * second)
        #expect(tracker.due(at: 3 * second).actions.count == 1)
        _ = tracker.captureEnded(.input("BuiltIn"), .captureFailed("boom"), at: 4 * second)
        #expect(tracker.nextDueTime() == 6 * second)
        #expect(tracker.fileStarted(.input("BuiltIn"), at: 6 * second).isEmpty)
    }

    /// A failed audio writer's status is final: its source starts again at once; failing again within
    /// `writerFailedAgainWithin` of that restart, it backs off, rising (D88).
    @Test func aFailedWriterStartsAgainAtOnceAndBacksOffWhenItFailsAgainSoon() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: nil, screens: [], at: 0)
        _ = tracker.fileStarted(.input("BuiltIn"), at: 0)
        let failed = tracker.captureEnded(.input("BuiltIn"), .writerFailed("-11800"), at: 30 * second)
        #expect(names(failed.events) == ["audio file writer failed: MacBook Pro Microphone"])
        #expect(tracker.due(at: 30 * second).actions.count == 1)
        _ = tracker.fileStarted(.input("BuiltIn"), at: 30 * second)
        _ = tracker.captureEnded(.input("BuiltIn"), .writerFailed("-11800"), at: 31 * second)
        #expect(tracker.nextDueTime() == 32 * second)
        #expect(tracker.due(at: 32 * second).actions.count == 1)
        _ = tracker.fileStarted(.input("BuiltIn"), at: 32 * second)
        _ = tracker.captureEnded(.input("BuiltIn"), .writerFailed("-11800"), at: 33 * second)
        #expect(tracker.nextDueTime() == 35 * second)
        #expect(tracker.due(at: 35 * second).actions.count == 1)
        // Past the window since its restart: at once again.
        _ = tracker.captureEnded(.input("BuiltIn"), .writerFailed("-11800"), at: 45 * second)
        #expect(tracker.due(at: 45 * second).actions.count == 1)
    }

    @Test func everyCaptureEndButADisconnectIsAFailure() {
        #expect(!AudioTracker.CaptureEnd.disconnected.isFailure)
        for end: AudioTracker.CaptureEnd in [.captureFailed("x"), .writerFailed("x"), .writerFellBehind, .diskFull] {
            #expect(end.isFailure)
        }
    }

    @Test func aDisconnectIsNoFailure() {
        #expect(!RecordingEvent.Kind.audioInputDisconnected.isFailure)
        #expect(!RecordingEvent.Kind.audioInputGap.isFailure)
        #expect(RecordingEvent.Kind.audioFileWriterFailed.isFailure)
        #expect(RecordingEvent.Kind.systemAudioFailed.isFailure)
    }

    @Test func theSystemAudioMovesToTheNewMainScreenWhenItsScreenGoes() {
        var tracker = AudioTracker(settings: settings(.none, systemAudio: true))
        #expect(tracker.begin(inputs: [], mainDisplayID: 1, screens: [1], at: 0).actions == [.startSystemAudio])
        tracker.systemAudioCaptures(displayID: 1)
        #expect(tracker.observeScreens(mainDisplayID: 1, connected: [1, 2], at: second) == AudioTracker.Step())
        let moved = tracker.observeScreens(mainDisplayID: 2, connected: [2], at: 2 * second)
        #expect(names(moved.events) == ["system audio stopped: System audio"])
        #expect(moved.actions == [.stop(.systemAudio)])
        let started = tracker.due(at: 3 * second)
        #expect(started.events.isEmpty)
        #expect(started.actions == [.startSystemAudio])
        #expect(names(tracker.fileStarted(.systemAudio, at: 4 * second)) == ["system audio started: System audio"])
        #expect(tracker.fileStarted(.systemAudio, at: 5 * second).isEmpty)
    }

    /// An event says what happened: a restart that fails before its file
    /// starts tells only its failure, so the failures are repeats (D65).
    @Test func theSystemAudioStartedOnlyOnceItsFileStarted() {
        var tracker = AudioTracker(settings: settings(.none, systemAudio: true))
        _ = tracker.begin(inputs: [], mainDisplayID: 1, screens: [1], at: 0)
        #expect(tracker.fileStarted(.systemAudio, at: 0).isEmpty)
        var events: [RecordingEvent] = []
        var now: Int64 = second
        for _ in 0..<4 {
            events += tracker.captureEnded(.systemAudio, .writerFailed("cannot start writing"), at: now).events
            now = tracker.nextDueTime() ?? now
            let restart = tracker.due(at: now)
            #expect(restart.actions == [.startSystemAudio])
            events += restart.events
        }
        #expect(names(events) == Array(repeating: "audio file writer failed: System audio", count: 4))
        #expect(names(tracker.fileStarted(.systemAudio, at: now + second)) == ["system audio started: System audio"])
    }

    @Test func anEventAboutAnAudioSourceNamesItAsAudioSourceNeverAsScreen() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: 1, screens: [1], at: 0)
        let appeared = tracker.observe([builtIn, usb], at: second).events
        #expect(appeared.map(\.audioSource) == ["Razer Seiren V3 Mini"])
        #expect(appeared.map(\.screen) == [nil])
    }

    @Test func anInputLostAgainWithoutADeviceChangeIsAFailure() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        #expect(names(tracker.captureEnded(.input("Razer"), .disconnected, at: second).events)
            == ["audio input disconnected: Razer Seiren V3 Mini"])
        // Still listed: tried again after the back-off, and lost again with no notice.
        #expect(tracker.due(at: 2 * second).actions == [.startInput(uid: "Razer", number: 2, name: "Razer Seiren V3 Mini")])
        let again = tracker.captureEnded(.input("Razer"), .disconnected, at: 3 * second)
        #expect(names(again.events) == ["audio input failed: Razer Seiren V3 Mini"])
        #expect(again.events.first?.errorDetail == AudioTracker.sourceLostAgain(.input("Razer")))
        #expect(again.events.first?.event.isFailure == true)
        #expect(tracker.nextDueTime() == 5 * second)
        #expect(tracker.sourcesShown.first { $0.id == .input("Razer") }?.state == .failedRetrying)
    }

    @Test func anInputLostAfterTheDeviceListChangedIsNoFailure() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        _ = tracker.captureEnded(.input("Razer"), .disconnected, at: second)
        _ = tracker.observe([builtIn], at: 2 * second)
        _ = tracker.observe([builtIn, usb], at: 3 * second)
        #expect(tracker.due(at: 4 * second).actions.count == 1)
        #expect(names(tracker.captureEnded(.input("Razer"), .disconnected, at: 5 * second).events)
            == ["audio input disconnected: Razer Seiren V3 Mini"])
    }

    @Test func theSystemAudioLostAgainWithoutAScreenChangeIsAFailure() {
        var tracker = AudioTracker(settings: settings(.none, systemAudio: true))
        _ = tracker.begin(inputs: [], mainDisplayID: 1, screens: [1], at: 0)
        #expect(names(tracker.captureEnded(.systemAudio, .disconnected, at: second).events) == ["system audio stopped: System audio"])
        #expect(tracker.due(at: 2 * second).actions == [.startSystemAudio])
        let again = tracker.captureEnded(.systemAudio, .disconnected, at: 3 * second)
        #expect(names(again.events) == ["system audio failed: System audio"])
        #expect(again.events.first?.errorDetail == AudioTracker.sourceLostAgain(.systemAudio))
        // After a screen change, a lost stream is a move again, no failure.
        #expect(tracker.due(at: 10 * second).actions == [.startSystemAudio])
        _ = tracker.observeScreens(mainDisplayID: 2, connected: [1, 2], at: 11 * second)
        #expect(names(tracker.captureEnded(.systemAudio, .disconnected, at: 12 * second).events) == ["system audio stopped: System audio"])
    }

    @Test func theFirstScreenChangeAfterTheStartLetsTheSystemAudioBeLostAgain() {
        var tracker = AudioTracker(settings: settings(.none, systemAudio: true))
        _ = tracker.begin(inputs: [], mainDisplayID: 1, screens: [1, 2], at: 0)
        // The main screen unplugged: the stream ends before the screen notice.
        #expect(names(tracker.captureEnded(.systemAudio, .disconnected, at: second).events) == ["system audio stopped: System audio"])
        _ = tracker.observeScreens(mainDisplayID: 2, connected: [2], at: second + second / 2)
        #expect(tracker.due(at: 3 * second).actions == [.startSystemAudio])
        // The new main screen unplugged too, its stream again ending before the notice.
        #expect(names(tracker.captureEnded(.systemAudio, .disconnected, at: 4 * second).events) == ["system audio stopped: System audio"])
    }

    @Test func aWriterThatFellBehindIsAFailureAndStartsAgain() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: 1, screens: [1], at: 0)
        let behind = tracker.captureEnded(.input("BuiltIn"), .writerFellBehind, at: second)
        #expect(names(behind.events) == ["audio file writer fell behind: MacBook Pro Microphone"])
        #expect(behind.events.first?.event.isFailure == true)
        #expect(tracker.nextDueTime() == 2 * second)
    }

    @Test func aFormerDefaultMicrophoneDefaultAgainWaitsTheSettleTime() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        _ = tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        var otherBuiltIn = builtIn
        otherBuiltIn.isDefault = false
        var defaultUSB = usb
        defaultUSB.isDefault = true
        _ = tracker.observe([otherBuiltIn, defaultUSB], at: 4 * second)
        _ = tracker.due(at: 5 * second)
        let back = tracker.observe([builtIn, usb], at: 8 * second)
        #expect(back.actions == [.stop(.input("Razer"))])
        #expect(tracker.due(at: 8 * second).actions.isEmpty)
        #expect(tracker.nextDueTime() == 9 * second)
        #expect(tracker.due(at: 9 * second).actions == [.startInput(uid: "BuiltIn", number: 1, name: "MacBook Pro Microphone")])
    }

    @Test func aFullDiskWaitsForRoom() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: 1, screens: [1], at: 0)
        #expect(names(tracker.captureEnded(.input("BuiltIn"), .diskFull, at: second).events) == ["disk full: MacBook Pro Microphone"])
        #expect(tracker.isWaitingForRoom)
        #expect(tracker.due(at: 10 * second).actions.isEmpty)
        tracker.roomAgain()
        #expect(tracker.due(at: 11 * second).actions.count == 1)
    }

    @Test func aChannelCountChangeStartsANewFile() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: 1, screens: [1], at: 0)
        var stereo = builtIn
        stereo.channelCount = .success(2)
        #expect(tracker.observe([stereo], at: second).actions == [.stop(.input("BuiltIn"))])
        #expect(tracker.due(at: 2 * second).actions == [.startInput(uid: "BuiltIn", number: 1, name: "MacBook Pro Microphone")])
    }

    @Test func anInputWithoutAUIDCannotBeRecordedAndSaysSo() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        var noUID = builtIn
        noUID.uid = nil
        #expect(tracker.begin(inputs: [noUID], mainDisplayID: 1, screens: [1], at: 0).notRecordable == ["MacBook Pro Microphone"])
    }

    @Test func twoInputsWithTheSameNameGetTheirOwnNumbersAndKeepTheName() {
        var tracker = AudioTracker(settings: settings(.allInputs))
        let twin = AudioInputInfo(name: "MacBook Pro Microphone", channelCount: 1, isDefault: false, transport: .usb, uid: "Twin")
        #expect(tracker.begin(inputs: [builtIn, twin], mainDisplayID: 1, screens: [1], at: 0).actions == [
            .startInput(uid: "BuiltIn", number: 1, name: "MacBook Pro Microphone"),
            .startInput(uid: "Twin", number: 2, name: "MacBook Pro Microphone"),
        ])
    }

    @Test func inputsAreNumberedInOrderOfAppearanceAndOneThatComesBackKeepsItsNumber() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [usb], mainDisplayID: 1, screens: [1], at: 0)
        _ = tracker.observe([], at: 2 * second)
        _ = tracker.observe([headset, builtIn], at: 3 * second)
        #expect(tracker.due(at: 4 * second).actions == [.startInput(uid: "BuiltIn", number: 2, name: "MacBook Pro Microphone")])
        _ = tracker.observe([usb, builtIn], at: 10 * second)
        #expect(tracker.due(at: 11 * second).actions == [.startInput(uid: "Razer", number: 1, name: "Razer Seiren V3 Mini")])
        #expect(tracker.sourcesShown.map(\.number) == [1, 2])
    }

    /// The sources shown are in the order of their numbers, the system audio (0) first.
    @Test func theSystemAudioIsShownFirstThenTheInputsByNumber() {
        var tracker = AudioTracker(settings: settings(.wired, systemAudio: true))
        _ = tracker.begin(inputs: [usb, builtIn], mainDisplayID: 1, screens: [1], at: 0)
        #expect(tracker.sourcesShown.map(\.number) == [0, 1, 2])
    }

    @Test func theSystemAudioIsNumberZero() {
        var tracker = AudioTracker(settings: settings(.none, systemAudio: true))
        _ = tracker.begin(inputs: [], mainDisplayID: 1, screens: [1], at: 0)
        #expect(tracker.sourcesShown.map(\.number) == [0])
        #expect(tracker.sourcesShown.map(\.label) == ["Audio 0 - System"])
    }

    @Test func sleepEndsEveryAudioFileAndWakeStartsThemAgain() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone, systemAudio: true))
        _ = tracker.begin(inputs: [builtIn], mainDisplayID: 1, screens: [1], at: 0)
        #expect(tracker.sleep() == [.stop(.input("BuiltIn")), .stop(.systemAudio)])
        #expect(tracker.nextDueTime() == nil)
        let woke = tracker.wake([builtIn], at: 100 * second)
        #expect(woke.actions.isEmpty)
        #expect(tracker.due(at: 101 * second).actions.count == 2)
    }

    /// An audio input with no audio keeps its capture: the window says so
    /// until its sound returns or its capture ends (D69).
    @Test func anInputWithNoAudioShowsItWhileItsCaptureRuns() {
        var tracker = AudioTracker(settings: settings(.wired))
        _ = tracker.begin(inputs: [usb], mainDisplayID: 1, screens: [1], at: 0)
        let state = { tracker.sourcesShown.first { $0.id == .input("Razer") }?.state }
        tracker.noAudio(.input("Razer"), true)
        #expect(state() == .noAudio)
        tracker.noAudio(.input("Razer"), false)
        #expect(state() == .recording)
        tracker.noAudio(.input("Razer"), true)
        _ = tracker.captureEnded(.input("Razer"), .captureFailed("x"), at: 1 * second)
        #expect(state() == .failedRetrying)
        // The next capture starts with sound until it says otherwise.
        let restarted = tracker.due(at: 2 * second)
        #expect(restarted.actions == [.startInput(uid: "Razer", number: 1, name: "Razer Seiren V3 Mini")])
        #expect(state() == .recording)
        // A source not recording takes no report.
        _ = tracker.stopAll()
        tracker.noAudio(.input("Razer"), true)
        #expect(state() != .noAudio)
    }

    /// After Stop a source no longer wanted reads `notRecorded`, one still wanted `asleep`: a calibration run leaves out
    /// the first.
    @Test func afterStopAllASourceNoLongerWantedIsNotRecordedAndOneStillWantedIsAsleep() {
        var tracker = AudioTracker(settings: settings(.defaultMicrophone))
        _ = tracker.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        _ = tracker.fileStarted(.input("BuiltIn"), at: 0)
        let state = { (uid: String) in tracker.sourcesShown.first { $0.id == .input(uid) }?.state }
        _ = tracker.stopAll()
        #expect(state("BuiltIn") == .asleep)
        var other = AudioTracker(settings: settings(.defaultMicrophone))
        _ = other.begin(inputs: [builtIn, usb], mainDisplayID: 1, screens: [1], at: 0)
        _ = other.fileStarted(.input("BuiltIn"), at: 0)
        let switched = AudioInputInfo(name: builtIn.name, channelCount: 1, isDefault: false, transport: .builtIn, uid: "BuiltIn")
        let newDefault = AudioInputInfo(name: usb.name, channelCount: 1, isDefault: true, transport: .usb, uid: "Razer")
        _ = other.observe([switched, newDefault], at: second)
        _ = other.stopAll()
        #expect(other.sourcesShown.first { $0.id == .input("BuiltIn") }?.state == .notRecorded)
    }
}
