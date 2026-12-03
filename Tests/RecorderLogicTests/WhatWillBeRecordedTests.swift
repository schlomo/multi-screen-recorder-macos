import Testing
@testable import RecorderLogic

@Suite struct WhatWillBeRecordedTests {
    private static let designFolder = OutputFolderProbe.usable(.bytes(3_100_000_000))

    private func section(
        _ edit: (inout Settings) -> Void = { _ in },
        screens: Result<[ScreenInfo], DeviceReadError> = .success(DesignExample.screens),
        audioInputs: [AudioInputInfo] = DesignExample.audioInputs,
        audioInputsError: DeviceReadError? = nil,
        outputFolder: OutputFolderProbe? = designFolder
    ) -> WhatWillBeRecorded {
        var settings = Settings.manual
        edit(&settings)
        return WhatWillBeRecorded(settings: settings, screens: screens,
            audioInputs: audioInputsError.map { .failure($0) } ?? .success(audioInputs), outputFolder: outputFolder)
    }

    /// Auto mode, the default: Native and Wired.
    private var defaultSection: WhatWillBeRecorded {
        WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens),
            audioInputs: .success(DesignExample.audioInputs), outputFolder: Self.designFolder)
    }

    /// The design's examples, which add the camera.
    private var designSection: WhatWillBeRecorded {
        WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens),
            audioInputs: .success(DesignExample.audioInputs), cameras: DesignExample.cameras, outputFolder: Self.designFolder)
    }

    /// The recording opens a camera another app uses without setting its format (`CameraTracker`'s `setsFormat`), and so
    /// does the calibration wizard's preview.
    @Test func aCameraAnotherAppUsesIsMarkedRunningElsewhereInTheRow() {
        var inUse = DesignExample.cameras[0]
        inUse.activeFormat = inUse.formats[0]
        inUse.isRunningElsewhere = true
        var idle = DesignExample.cameras[0]
        idle.uniqueID = "Idle"
        idle.name = "Idle Camera"
        let shown = WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens), audioInputs: .success(DesignExample.audioInputs),
            cameras: [inUse, idle], outputFolder: Self.designFolder)
        #expect(shown.cameras.prefix(2).map(\.isRunningElsewhere) == [true, false])
        #expect(shown.cameras[0].format == inUse.activeFormat)
    }

    @Test func theDefaultsWithTheDesignsDevices() {
        #expect(defaultSection.withoutDetails == WhatWillBeRecorded(
            settingsLine: "Settings: Auto (resolution Native, audio mode Wired, camera mode All real), system audio on, limit cameras on",
            screensError: nil,
            screens: [
                .init(number: 1, name: "Built-in Retina Display", looksLike: "1728×1117", drawnAt: "3456×2234",
                      recordsAt: "1728×1116", gigabytesPerHour: "1.0"),
                .init(number: 2, name: "LG HDR 4K", looksLike: "3840×2160", drawnAt: "3840×2160",
                      recordsAt: "3840×2160", gigabytesPerHour: "4.1"),
            ],
            audioError: nil,
            audio: [
                .init(source: .systemAudio(isRecorded: true), channels: "stereo", isRecorded: true, gigabytesPerHour: "0.1"),
                .init(source: .audioInput(1, name: "MacBook Pro Microphone (default)"), channels: "1 channel", isRecorded: true,
                      gigabytesPerHour: "0.1"),
                .init(source: .audioInput(2, name: "RØDE Wireless GO II RX"), channels: "2 channels", isRecorded: true,
                      gigabytesPerHour: "0.1"),
            ],
            total: .init(gigabytesPerHour: "5.3", need: "2 hours need 10.7 GB, 3.1 GB free."),
            outputFolder: "Files go to ~/Movies/Multi Screen Recorder",
            continuity: "Recording continues when screens, cameras or audio sources change."))
    }

    @Test func the1080pSettingsOfBeforeAutoModeRecordSmallerFiles() {
        #expect(section().screens.map(\.recordsAt) == ["1670×1080", "1920×1080"])
        #expect(section().total == .init(gigabytesPerHour: "2.2", need: "2 hours need 4.3 GB, 3.1 GB free."))
    }

    @Test func theColumns() {
        #expect(WhatWillBeRecorded.columns == ["Source", "Looks like", "Drawn at", "Records at", "GB/h max"])
    }

    /// The table with its total row, and the line of what the required
    /// recording hours need, in docs/design/recorder.md, as Markdown.
    @Test func theDesignShowsTheExample() throws {
        let example = designSection
        var lines = ["| " + WhatWillBeRecorded.columns.joined(separator: " | ") + " |",
                     "|" + String(repeating: "---|", count: WhatWillBeRecorded.columns.count)]
        let rows = example.screenRows + example.cameraRows + example.audioRows + [try #require(example.totalRow)]
        lines += rows.map { "| " + $0.cells.joined(separator: " | ") + " |" }
        lines += ["", try #require(example.total?.need)]
        #expect(try repositoryFile("docs/design/recorder.md").contains(lines.joined(separator: "\n") + "\n"))
    }

    /// The total is the table's last row, in the GB/h max column.
    @Test func theTotalIsARowWithItsValueInTheLastColumn() {
        #expect(defaultSection.totalRow == .init(source: nil, values: ["", "", "", "5.3"], isRecorded: true))
        #expect(defaultSection.totalRow?.cells == ["Total", "", "", "", "5.3"])
        #expect(section(screens: .failure(DeviceReadError("no screen"))).totalRow == nil)
    }

    /// The screens by number, then the audio sources by number, the system audio (0) first.
    @Test func oneTableHasTheScreenRowsThenTheAudioRowsAndSystemAudioFirst() {
        let example = defaultSection
        #expect(example.screenRows.map(\.cells) == [
            ["Screen 1 - Built-in Retina Display", "1728×1117", "3456×2234", "1728×1116", "1.0"],
            ["Screen 2 - LG HDR 4K", "3840×2160", "3840×2160", "3840×2160", "4.1"],
        ])
        #expect(example.audioRows.map(\.cells) == [
            ["Audio 0 - System", "", "", "stereo", "0.1"],
            ["Audio 1 - MacBook Pro Microphone (default)", "", "", "1 channel", "0.1"],
            ["Audio 2 - RØDE Wireless GO II RX", "", "", "2 channels", "0.1"],
        ])
        #expect((example.screenRows + example.audioRows).map(\.source?.kind)
            == [.screen, .screen, .systemAudio, .audioInput, .audioInput])
    }

    @Test func aSourceNotRecordedIsARowWithNotRecordedAndIsDimmed() {
        let rows = section({ $0.audioMode = .wired }, audioInputs: DesignExample.audioInputs + [AudioInputInfo(
            name: "AirPods", channelCount: 1, isDefault: false, transport: .bluetooth, uid: "A")]).audioRows
        #expect(rows.last { $0.cells[0] == "AirPods (Bluetooth)" }?.withoutDetails
            == .init(source: .audioInput(nil, name: "AirPods (Bluetooth)"), values: ["", "", "1 channel", "-"], isRecorded: false))
    }

    @Test func anUnreadableRecordedInputIsARowWithUnknown() {
        let rows = section(audioInputs: [Self.unreadable(isDefault: true)]).audioRows
        #expect(rows[1].cells == ["Audio 1 - X (default)", "", "", "cannot be read", "?"])
    }

    @Test func everyRowHasOneCellPerColumn() {
        let example = section(audioInputs: DesignExample.audioInputs + [Self.unreadable(isDefault: false)])
        for row in example.screenRows + example.audioRows { #expect(row.cells.count == WhatWillBeRecorded.columns.count) }
    }

    @Test func recordsAtFollowsTheResolution() {
        #expect(section { $0.resolution = .native }.screens.map(\.recordsAt) == ["1728×1116", "3840×2160"])
        #expect(section { $0.resolution = .p720 }.screens.map(\.recordsAt) == ["1112×720", "1280×720"])
    }

    /// D55: recorded inputs are numbered from 1 in the order listed, as
    /// the recording numbers them at its start; one not recorded gets no
    /// number, the system audio is 0.
    @Test func recordedInputsAreNumberedInOrderAndOnesNotRecordedGetNoNumber() {
        let audio = section({ $0.audioMode = .wired },
                            audioInputs: [Self.airPods] + DesignExample.audioInputs + [Self.virtualInput]).audio
        #expect(audio.map(\.source.number) == [0, 1, 2, nil, nil])
        #expect(audio.map(\.source.text) == [
            "Audio 0 - System", "Audio 1 - MacBook Pro Microphone (default)", "Audio 2 - RØDE Wireless GO II RX",
            "AirPods (Bluetooth)", "Loopback (virtual)",
        ])
    }

    /// D55: the window numbers only what the recording records; it opens
    /// an input by its Core Audio UID, so one without is not recorded.
    @Test func anInputWithoutAUIDIsNotRecordedAndGetsNoNumber() {
        let noUID = AudioInputInfo(name: "Mystery", channelCount: 1, isDefault: false, transport: .usb)
        let withNoUID = section({ $0.audioMode = .wired }, audioInputs: [noUID] + DesignExample.audioInputs)
        #expect(withNoUID.audio[3].withoutDetails == .init(source: .audioInput(nil, name: "Mystery (no device ID)"), channels: "1 channel",
                                            isRecorded: false, gigabytesPerHour: "-"))
        #expect(withNoUID.audio.map(\.source.number) == [0, 1, 2, nil])
        #expect(withNoUID.total == section { $0.audioMode = .wired }.total)
    }

    /// D55: the window's numbers are the recording's, also when an input has no UID.
    @Test func theWindowNumbersTheInputsAsTheRecordingDoes() {
        var settings = Settings.manual
        settings.audioMode = .allInputs
        let inputs = [
            AudioInputInfo(name: "A", channelCount: 1, isDefault: false, transport: .usb, uid: "A"),
            AudioInputInfo(name: "No UID", channelCount: 1, isDefault: true, transport: .usb),
            AudioInputInfo(name: "B", channelCount: 2, isDefault: false, transport: .bluetooth, uid: "B"),
        ]
        let window = WhatWillBeRecorded(settings: settings, screens: .success(DesignExample.screens),
                                        audioInputs: .success(inputs), outputFolder: nil)
        var tracker = AudioTracker(settings: settings)
        let started = tracker.begin(inputs: inputs, mainDisplayID: 1, screens: [1], at: 0).actions.compactMap { action -> String? in
            if case .startInput(_, let number, let name) = action { "\(number) \(name)" } else { nil }
        }
        let numbered = window.audio.compactMap { audio in audio.source.number.flatMap { $0 > 0 ? "\($0) \(audio.name)" : nil } }
        #expect(started == ["1 A", "2 B"])
        #expect(numbered == started)
    }

    @Test func audioModeNoneRecordsNoInputAndNoAudioInputsGuideTrack() {
        let none = section { $0.audioMode = .none }
        #expect(none.audio.dropFirst().allSatisfy { !$0.isRecorded && $0.gigabytesPerHour == "-" })
        #expect(none.audio.first?.isRecorded == true)
        #expect(none.screens.map(\.gigabytesPerHour) == ["0.9", "1.0"])
    }

    @Test func noInputIsRecordedWithoutADefault() {
        let inputs = DesignExample.audioInputs.map {
            AudioInputInfo(name: $0.name, channelCount: $0.channelCount, isDefault: false)
        }
        let audio = section(audioInputs: inputs).audio
        #expect(audio.map(\.source.text) == ["Audio 0 - System", "MacBook Pro Microphone", "RØDE Wireless GO II RX"])
        #expect(audio.dropFirst().allSatisfy { !$0.isRecorded })
    }

    @Test func autoModeIgnoresTheSlidersAndRecordsNativeAndWired() {
        let auto = section { $0.auto = true; $0.resolution = .p720; $0.audioMode = .none }
        #expect(auto.screens == defaultSection.screens)
        #expect(auto.audio == defaultSection.audio)
    }

    private static let airPods = AudioInputInfo(name: "AirPods", channelCount: 1, isDefault: false, transport: .bluetooth, uid: "AirPods")
    private static let virtualInput = AudioInputInfo(name: "Loopback", channelCount: 2, isDefault: false, transport: .virtual, uid: "Loopback")

    @Test func wiredRecordsTheDefaultAndWiredInputsButNotBluetoothOrVirtualOnes() {
        let audio = section({ $0.audioMode = .wired },
                            audioInputs: DesignExample.audioInputs + [Self.airPods, Self.virtualInput]).audio
        #expect(audio.map(\.isRecorded) == [true, true, true, false, false])
        #expect(audio[3].gigabytesPerHour == "-")
    }

    @Test func allRecordsEveryInput() {
        let audio = section({ $0.audioMode = .allInputs },
                            audioInputs: DesignExample.audioInputs + [Self.airPods, Self.virtualInput]).audio
        #expect(audio.map(\.isRecorded) == [true, true, true, true, true])
    }

    @Test func aBluetoothDefaultMicrophoneIsRecordedInEveryModeButNone() {
        let headset = AudioInputInfo(name: "AirPods", channelCount: 1, isDefault: true, transport: .bluetooth, uid: "AirPods")
        for mode in AudioMode.allCases {
            let audio = section({ $0.audioMode = mode }, audioInputs: [headset]).audio
            #expect(audio[1].isRecorded == (mode != .none))
        }
    }

    @Test func theTextForMSRCheckIsOneTableAndTheTotal() {
        #expect(defaultSection.text == """
            What will be recorded
              Settings: Auto (resolution Native, audio mode Wired, camera mode All real), system audio on, limit cameras on
              Source                                      Looks like  Drawn at   Records at  GB/h max
              ───────────────────────────────────────────────────────────────────────────────────────
              Screen 1 - Built-in Retina Display          1728×1117   3456×2234  1728×1116        1.0
              Screen 2 - LG HDR 4K                        3840×2160   3840×2160  3840×2160        4.1
              ───────────────────────────────────────────────────────────────────────────────────────
              Audio 0 - System                                                   stereo           0.1
              Audio 1 - MacBook Pro Microphone (default)                         1 channel        0.1
              Audio 2 - RØDE Wireless GO II RX                                   2 channels       0.1
              ───────────────────────────────────────────────────────────────────────────────────────
              Total                                                                               5.3
              2 hours need 10.7 GB, 3.1 GB free.
              Files go to ~/Movies/Multi Screen Recorder

            """)
    }

    @Test func theDesignShowsTheTextOfMSRCheck() throws {
        #expect(try repositoryFile("docs/design/recorder.md").contains("```\n\(designSection.text)```\n"))
    }

    // The settings line, and why an input is not recorded.

    // Why an input is not recorded, after its name in parentheses: the reason comes from the rule that does not record it.

    private func reason(_ transport: DeviceTransport, isDefault: Bool = false, uid: String? = "U", mode: AudioMode) -> String? {
        var settings = Settings.manual
        settings.audioMode = mode
        return settings.reasonNotRecorded(AudioInputInfo(name: "X", channelCount: 1, isDefault: isDefault, transport: transport, uid: uid))
    }

    @Test(arguments: [(DeviceTransport.virtual, "virtual"), (.bluetooth, "Bluetooth"), (.bluetoothLE, "Bluetooth"),
                      (.aggregate, "aggregate"), (.airPlay, "AirPlay"), (.continuityCapture, "Continuity Capture"),
                      (.unknown, "unknown connection"), (.unreadable, "unknown connection")])
    func underWiredAnInputThatIsNotWiredSaysItsConnection(transport: DeviceTransport, expected: String) {
        #expect(reason(transport, mode: .wired) == expected)
        #expect(reason(transport, isDefault: true, mode: .wired) == nil)
        #expect(reason(transport, mode: .allInputs) == nil)
    }

    @Test(arguments: DeviceTransport.allCases.filter(\.isWired))
    func underWiredAWiredInputIsRecordedAndNeedsNoReason(transport: DeviceTransport) {
        #expect(reason(transport, mode: .wired) == nil)
    }

    @Test(arguments: AudioMode.allCases)
    func anInputWithoutADeviceIDSaysSoWhereTheModeWantsIt(mode: AudioMode) {
        let wanted = reason(.usb, isDefault: true, uid: nil, mode: mode)
        #expect(wanted == (mode == .none ? nil : "no device ID"))
        #expect(reason(.usb, uid: nil, mode: .allInputs) == "no device ID")
        #expect(reason(.usb, uid: nil, mode: .wired) == "no device ID")
        #expect(reason(.virtual, uid: nil, mode: .wired) == "virtual")
    }

    @Test(arguments: DeviceTransport.allCases)
    func underNoneAndDefaultMicrophoneTheSettingsLineGivesTheReasonNotTheName(transport: DeviceTransport) {
        #expect(reason(transport, mode: .none) == nil)
        #expect(reason(transport, mode: .defaultMicrophone) == nil)
    }

    /// Auto mode records Wired whatever the stored audio mode says, and so does the reason.
    @Test func autoModeGivesTheReasonsOfWiredWhateverTheStoredAudioModeIs() {
        var settings = Settings.defaults
        settings.auto = true
        settings.audioMode = .allInputs
        func input(_ transport: DeviceTransport) -> AudioInputInfo {
            AudioInputInfo(name: "X", channelCount: 1, isDefault: false, transport: transport, uid: "U")
        }
        #expect(settings.reasonNotRecorded(input(.virtual)) == "virtual")
        #expect(settings.reasonNotRecorded(input(.bluetooth)) == "Bluetooth")
        #expect(settings.reasonNotRecorded(input(.usb)) == nil)
    }

    @Test func theNumberDigitsAreThoseOfTheHighestAudioNumber() {
        #expect(defaultSection.numberDigits == 1)
        let ten = (1...10).map { AudioInputInfo(name: "M\($0)", channelCount: 1, isDefault: $0 == 1, transport: .usb, uid: "U\($0)") }
        var settings = Settings.defaults
        settings.auto = false
        settings.audioMode = .allInputs
        let many = WhatWillBeRecorded(settings: settings, screens: .success([]), audioInputs: .success(ten), outputFolder: nil)
        #expect(many.numberDigits == 2)
        #expect(WhatWillBeRecorded(settings: settings, screens: .success([]), audioInputs: .success([]), outputFolder: nil).numberDigits == 1)
    }

    /// The blank where the number would be is as wide as the widest number's, so the names line up.
    @Test func theNamesLineUpWithTwoDigitNumbers() {
        var settings = Settings.defaults
        settings.auto = false
        settings.audioMode = .allInputs
        let inputs = (1...10).map { AudioInputInfo(name: "Mic\($0)", channelCount: 1, isDefault: $0 == 1, transport: .usb, uid: "U\($0)") }
            + [AudioInputInfo(name: "Mystery", channelCount: 1, isDefault: false, transport: .usb)]
        let lines = WhatWillBeRecorded(settings: settings, screens: .success([]), audioInputs: .success(inputs), outputFolder: nil)
            .text.split(separator: "\n")
        let numbered = lines.first { $0.contains("Audio 10 - Mic10") }
        let notRecorded = lines.first { $0.contains("Mystery") }
        #expect(numbered?.ranges(of: "Mic10").first?.lowerBound.utf16Offset(in: numbered ?? "")
            == notRecorded?.ranges(of: "Mystery").first?.lowerBound.utf16Offset(in: notRecorded ?? ""))
        #expect(numbered != nil && notRecorded != nil)
    }

    @Test func theReasonFollowsTheNameInTheTable() {
        let rows = section({ $0.audioMode = .wired }, audioInputs: [Self.virtualInput, Self.airPods,
            AudioInputInfo(name: "Mystery", channelCount: 1, isDefault: false, transport: .usb)]).audioRows
        #expect(rows.compactMap { $0.source?.name }.suffix(3) == ["Loopback (virtual)", "AirPods (Bluetooth)", "Mystery (no device ID)"])
        let withoutAudio = section({ $0.audioMode = .none }, audioInputs: [Self.virtualInput]).audioRows
        let names = withoutAudio.compactMap { $0.source?.name }
        #expect(names.contains("Loopback"))
    }

    /// The numbered rows read 0, 1, 2 … without a gap; inputs not recorded follow, in device order.
    @Test func inputsNotRecordedComeAfterTheNumberedRows() {
        let other = AudioInputInfo(name: "Zed", channelCount: 1, isDefault: false, transport: .virtual, uid: "Z")
        let shown = WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens),
            audioInputs: .success([Self.virtualInput, Self.airPods] + DesignExample.audioInputs + [other]), outputFolder: nil)
        #expect(shown.audioRows.map { $0.source?.number } == [0, 1, 2, nil, nil, nil])
        #expect(shown.audioRows.suffix(3).compactMap { $0.source?.name } == ["Loopback (virtual)", "AirPods (Bluetooth)", "Zed (virtual)"])
    }

    @Test func theSettingsLineNamesTheEffectiveSettings() {
        #expect(defaultSection.settingsLine == "Settings: Auto (resolution Native, audio mode Wired, camera mode All real), system audio on, limit cameras on")
        #expect(section { $0.systemAudio = false; $0.audioMode = .allInputs }.settingsLine
            == "Settings: resolution 1080p, audio mode All, camera mode All real, system audio off, limit cameras on")
        #expect(section { $0.auto = true; $0.resolution = .p720; $0.audioMode = .none }.settingsLine
            == "Settings: Auto (resolution Native, audio mode Wired, camera mode All real), system audio on, limit cameras on")
    }

    @Test func underNoneOrDefaultMicrophoneTheSettingsLineGivesTheReason() {
        #expect(section { $0.audioMode = .none }.settingsLine
            == "Settings: resolution 1080p, audio mode None (no audio input is recorded), camera mode All real, system audio on, limit cameras on")
        #expect(section { $0.audioMode = .defaultMicrophone }.settingsLine
            == "Settings: resolution 1080p, audio mode Default microphone (only the default microphone is recorded), camera mode All real, system audio on, limit cameras on")
    }

    @Test func underNoneOrDefaultCameraTheSettingsLineGivesTheReason() {
        #expect(section { $0.cameraMode = CameraMode.none }.settingsLine.contains("camera mode None (no camera is recorded), "))
        #expect(section { $0.cameraMode = .defaultCamera }.settingsLine
            .contains("camera mode Default camera (only the default camera is recorded), "))
    }

    // Cameras (D74).

    private static let builtInCamera = CameraInfo(
        uniqueID: "A", name: "FaceTime HD Camera", isDefault: true, isVirtual: false,
        formats: [CameraFormat(size: FrameSize(width: 1920, height: 1080), maxFramesPerSecond: 30)])
    private static let brio = CameraInfo(
        uniqueID: "B", name: "Logitech BRIO", isDefault: false, isVirtual: false,
        formats: [CameraFormat(size: FrameSize(width: 3840, height: 2160), maxFramesPerSecond: 30)])
    private static let obs = CameraInfo(
        uniqueID: "C", name: "OBS Virtual Camera", isDefault: false, isVirtual: true,
        formats: [CameraFormat(size: FrameSize(width: 1280, height: 720), maxFramesPerSecond: 30)])

    @Test func theCamerasFollowTheScreensTheRecordedOnesNumberedTheDefaultFirst() throws {
        let shown = WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens), audioInputs: .success(DesignExample.audioInputs),
            cameras: [Self.obs, Self.brio, Self.builtInCamera], outputFolder: nil)
        let videoFileRate = { (size: FrameSize) in
            DiskEstimate.gigabytesPerHour(DiskEstimate.videoFileBytesPerHour(frameSize: size, settings: .defaults))
        }
        #expect(shown.cameraRows.map(\.cells) == [
            ["Camera 1 - FaceTime HD Camera (default)", "", "", "1920×1080", videoFileRate(FrameSize(width: 1920, height: 1080))],
            // At most 1920×1080 (D74).
            ["Camera 2 - Logitech BRIO", "", "", "1920×1080", videoFileRate(FrameSize(width: 1920, height: 1080))],
            ["OBS Virtual Camera (virtual)", "", "", "-", "-"],
        ])
        #expect(shown.cameraRows.map(\.isRecorded) == [true, true, false])
        let withoutCameras = WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens), audioInputs: .success(DesignExample.audioInputs),
            outputFolder: nil)
        #expect(shown.total != nil && withoutCameras.total != nil)
        #expect(shown.total?.gigabytesPerHour != withoutCameras.total?.gigabytesPerHour)
        let lines = shown.text.split(separator: "\n").map(String.init)
        let cameraLine = try #require(lines.firstIndex { $0.contains("Camera 1 - FaceTime HD Camera") })
        let audioLine = try #require(lines.firstIndex { $0.contains("Audio 0 - System") })
        #expect(cameraLine < audioLine)
        #expect(lines.contains { $0.hasPrefix("  " + String(repeating: " ", count: "Camera 1 - ".count) + "OBS Virtual Camera (virtual)") })
    }

    /// Each recorded camera's calibration follows the table (D94); the worst one colours the start window's button.
    @Test func eachRecordedSourceShowsItsCalibrationLevel() throws {
        let shown = WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens), audioInputs: .success(Self.inputs),
            cameras: [Self.obs, Self.brio, Self.builtInCamera], outputFolder: nil)
        let format = try #require(Self.builtInCamera.chosenFormat(resolution: Settings.defaults.effectiveResolution))
        let calibration = Calibration(
            cameras: [
                .init(uniqueID: "A", name: "FaceTime HD Camera", format: format.description, pictureDelay: 0.042, measured: "2026-12-02"),
                .init(uniqueID: "B", name: "Logitech BRIO", format: "1280×720 at 30 fps", pictureDelay: 0.04, measured: "2026-12-01"),
            ],
            microphones: [.init(uid: "mic", name: "MacBook Pro Microphone", audioInputDelay: 0.012, measured: "2026-12-03")])
        #expect(shown.calibrationText(calibration) == """
            Calibration: full for 2 of 4 sources (basic sync: Camera 2 - Logitech BRIO, Audio 0 - System); recommended: msr calibrate
              Camera 1 - FaceTime HD Camera (default): full calibration (picture delay 42 ms, measured 2026-12-02)
              Camera 2 - Logitech BRIO: basic sync (measured in 1280×720 at 30 fps, calibrate again)
              Audio 0 - System: basic sync
              Audio 1 - MacBook Pro Microphone (default): full calibration (audio input delay 12 ms, measured 2026-12-03)

            """)
        #expect(shown.calibrationText(Calibration()).hasPrefix(
            "Calibration: basic sync; full calibration recommended: msr calibrate\n  Camera 1 - FaceTime HD Camera (default): basic sync\n"))
        let everything = calibration.merging(Calibration(
            cameras: [.init(uniqueID: "B", name: "Logitech BRIO", format: try #require(Self.brio.chosenFormat(
                resolution: Settings.defaults.effectiveResolution, limited: Settings.defaults.limitCameras)).description,
                            pictureDelay: 0.04, measured: "2026-12-03")],
            systemAudio: .init(delay: -0.03, measured: "2026-12-03")))
        #expect(shown.calibrationText(everything).hasPrefix("Calibration: full\n"))
        #expect(shown.calibrationText(everything).contains("  Audio 0 - System: full calibration (system audio delay -30 ms, measured 2026-12-03)\n"))
    }

    /// An input the last run heard nothing from is listed as such and is neither counted in the summary nor recommended.
    @Test func anInputTheLastRunHeardNothingFromIsListedAndNotCounted() {
        var settings = Settings.defaults
        settings.auto = false
        settings.cameraMode = .none
        settings.audioMode = .allInputs
        settings.systemAudio = false
        let dock = AudioInputInfo(name: "CalDigit Line In", channelCount: 1, isDefault: false, uid: "dock")
        let shown = WhatWillBeRecorded(
            settings: settings, screens: .success(DesignExample.screens), audioInputs: .success(Self.inputs + [dock]), outputFolder: nil)
        let microphone = Calibration.Microphone(uid: "mic", name: "MacBook Pro Microphone", audioInputDelay: 0.012, measured: "2026-12-03")
        let silent = Calibration.Microphone.notMeasurable(uid: "dock", name: "CalDigit Line In", measured: "2026-12-03")
        #expect(shown.calibrationText(Calibration(microphones: [microphone, silent])) == """
            Calibration: full
              Audio 1 - MacBook Pro Microphone (default): full calibration (audio input delay 12 ms, measured 2026-12-03)
              Audio 2 - CalDigit Line In: basic sync (the last calibration heard nothing from it)

            """)
        #expect(shown.calibrationText(Calibration(microphones: [silent])) == """
            Calibration: basic sync; full calibration recommended: msr calibrate
              Audio 1 - MacBook Pro Microphone (default): basic sync
              Audio 2 - CalDigit Line In: basic sync (the last calibration heard nothing from it)

            """)
        #expect(Calibration.Summary(of: shown.calibrationLevels(Calibration(microphones: [microphone, silent])).map(\.level)) == .full)
    }

    /// The mouse-over is one short line per source, no "(default)", the day said once when the sources share it.
    @Test func theCalibrationTooltipHasOneShortLinePerSourceAndSaysTheDayOnce() throws {
        let shown = WhatWillBeRecorded(
            settings: .defaults, screens: .success(DesignExample.screens), audioInputs: .success(Self.inputs),
            cameras: [Self.brio, Self.builtInCamera], outputFolder: nil)
        let format = try #require(Self.builtInCamera.chosenFormat(resolution: Settings.defaults.effectiveResolution))
        let sameDay = Calibration(
            cameras: [.init(uniqueID: "A", name: "FaceTime HD Camera", format: format.description, pictureDelay: 0.042, measured: "2026-12-03")],
            microphones: [.init(uid: "mic", name: "MacBook Pro Microphone", audioInputDelay: 0.012, measured: "2026-12-03")])
        #expect(shown.calibrationTooltip(sameDay, notes: ["A note."]) == """
            \(Calibration.buttonHelp)

            Camera 1 - FaceTime HD Camera: full, 42 ms
            Camera 2 - Logitech BRIO: basic sync
            Audio 0 - System: basic sync
            Audio 1 - MacBook Pro Microphone: full, 12 ms
            Measured 2026-12-03.
            A note.
            """)
        let otherDays = sameDay.merging(Calibration(
            microphones: [.init(uid: "mic", name: "MacBook Pro Microphone", audioInputDelay: 0.012, measured: "2026-12-01")]))
        let lines = shown.calibrationTooltip(otherDays, notes: []).split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.contains("Camera 1 - FaceTime HD Camera: full, 42 ms, 2026-12-03"))
        #expect(lines.contains("Audio 1 - MacBook Pro Microphone: full, 12 ms, 2026-12-01"))
        #expect(!lines.contains { $0.hasPrefix("Measured") })
        #expect(lines.dropFirst(2).allSatisfy { $0.count <= 60 }, "\(lines)")
    }

    private static let inputs = [AudioInputInfo(name: "MacBook Pro Microphone", channelCount: 1, isDefault: true, uid: "mic")]

    /// Without a recorded camera, audio input or system audio there is nothing to calibrate; the system audio of a
    /// recording without a screen cannot be measured against one.
    @Test func theCalibrationCoversTheRecordedSourcesOnly() {
        func states(_ edit: (inout Settings) -> Void, screens: [ScreenInfo] = DesignExample.screens) -> [String] {
            var settings = Settings.defaults
            edit(&settings)
            return WhatWillBeRecorded(
                settings: settings, screens: .success(screens), audioInputs: .success(Self.inputs), cameras: [Self.builtInCamera],
                outputFolder: nil).calibrationLevels(Calibration()).map(\.label)
        }
        #expect(states { _ in } == ["Camera 1 - FaceTime HD Camera (default)", "Audio 0 - System", "Audio 1 - MacBook Pro Microphone (default)"])
        #expect(states({ $0.auto = false; $0.cameraMode = .none; $0.audioMode = .none; $0.systemAudio = false }).isEmpty)
        #expect(states({ $0.auto = false; $0.cameraMode = .none; $0.audioMode = .none }) == ["Audio 0 - System"])
        #expect(states({ $0.auto = false; $0.cameraMode = .none; $0.systemAudio = false }) == ["Audio 1 - MacBook Pro Microphone (default)"])
        #expect(states({ $0.auto = false; $0.audioMode = .none; $0.systemAudio = false }) == ["Camera 1 - FaceTime HD Camera (default)"])
        #expect(!states({ _ in }, screens: []).contains("Audio 0 - System"))
        #expect(WhatWillBeRecorded(
            settings: .defaults, screens: .success([]), audioInputs: .success([]), cameras: [], outputFolder: nil)
            .calibrationText(Calibration()) == "")
    }

    /// Only the recorded cameras colour the calibration button, the built-in camera like any other (D94): one left
    /// out by the camera mode, the recording resolution None, a missing Camera permission or its own rule changes nothing.
    @Test func onlyRecordedCamerasCountForTheCalibrationButtonTheBuiltInCameraToo() throws {
        let format = try #require(Self.builtInCamera.chosenFormat(resolution: Settings.defaults.effectiveResolution))
        let builtInCalibrated = Calibration(cameras: [
            .init(uniqueID: "A", name: "FaceTime HD Camera", format: format.description, pictureDelay: 0.05, measured: "2026-12-03"),
        ])
        func level(_ calibration: Calibration, _ edit: (inout Settings) -> Void = { _ in },
                   cameraPermissionDenied: Bool = false) -> Calibration.Summary? {
            var settings = Settings.defaults
            edit(&settings)
            settings.audioMode = .none
            settings.systemAudio = false
            settings.auto = false
            let shown = WhatWillBeRecorded(
                settings: settings, screens: .success(DesignExample.screens), audioInputs: .success(DesignExample.audioInputs),
                cameras: [Self.obs, Self.brio, Self.builtInCamera], cameraPermissionDenied: cameraPermissionDenied, outputFolder: nil)
            return Calibration.Summary(of: shown.calibrationLevels(calibration).map(\.level))
        }
        let defaultCameraOnly: (inout Settings) -> Void = { $0.cameraMode = .defaultCamera }
        #expect(level(builtInCalibrated, defaultCameraOnly) == .full)
        #expect(level(Calibration(), defaultCameraOnly) == .basic)
        // The virtual camera, left out by the camera mode All real, is never calibrated and changes nothing.
        #expect(level(builtInCalibrated, { $0.cameraMode = .real }) == .partlyFull)
        let brioCalibrated = builtInCalibrated.merging(Calibration(cameras: [
            .init(uniqueID: "B", name: "Logitech BRIO", format: try #require(Self.brio.chosenFormat(
                resolution: Settings.defaults.effectiveResolution, limited: Settings.defaults.limitCameras)).description,
                  pictureDelay: 0.04, measured: "2026-12-03"),
        ]))
        #expect(level(brioCalibrated, { $0.cameraMode = .real }) == .full)
        #expect(level(Calibration()) { $0.cameraMode = CameraMode.none } == nil)
        #expect(level(Calibration()) { $0.resolution = RecordingResolution.none } == nil)
        #expect(level(Calibration(), cameraPermissionDenied: true) == nil)
    }

    private static let lidInput = AudioInputInfo(
        name: "MacBook Pro Microphone", channelCount: .success(1), isDefault: true, transport: .builtIn, uid: "mic", isLidClosed: true)
    private static let lidCamera = CameraInfo(
        uniqueID: "A", name: "FaceTime HD Camera", isDefault: true, isVirtual: false,
        formats: [CameraFormat(size: FrameSize(width: 1920, height: 1080), maxFramesPerSecond: 30)], transport: .builtIn, isLidClosed: true)

    /// With the lid closed the built-in camera and the internal microphone are left out, shown "lid closed", with no calibration row.
    @Test func withTheLidClosedTheBuiltInCameraAndTheInternalMicrophoneAreLeftOutAndNoProblem() {
        var settings = Settings.defaults
        settings.systemAudio = false
        let shown = WhatWillBeRecorded(
            settings: settings, screens: .success(DesignExample.screens), audioInputs: .success([Self.lidInput]), cameras: [Self.lidCamera],
            outputFolder: nil)
        #expect(shown.text.contains("FaceTime HD Camera (default) (lid closed)"))
        #expect(shown.text.contains("MacBook Pro Microphone (default) (lid closed)"))
        #expect(shown.cameras.allSatisfy { !$0.isRecorded } && shown.audio.allSatisfy { !$0.isRecorded })
        #expect(shown.calibrationLevels(Calibration()).isEmpty)
        #expect(shown.calibrationText(Calibration()) == "")
        #expect(unreadableRecordedInputs([Self.lidInput], settings: settings).isEmpty)
    }

    @Test func underAllTheVirtualCameraIsRecordedAndAtTheResolutionNoneNoCamera() {
        var all = Settings.defaults
        all.auto = false
        all.cameraMode = .allCameras
        let allShown = WhatWillBeRecorded(settings: all, screens: .success([]), audioInputs: .success([]), cameras: [Self.obs], outputFolder: nil)
        #expect(allShown.cameraRows.map(\.isRecorded) == [true])
        all.resolution = .none
        let audioOnly = WhatWillBeRecorded(settings: all, screens: .success([]), audioInputs: .success([]), cameras: [Self.obs], outputFolder: nil)
        #expect(audioOnly.cameraRows.map(\.cells) == [["OBS Virtual Camera", "", "", "-", "-"]])
    }

    @Test func anIPhoneCameraIsRecordedOnlyUnderAllAndSaysWhy() {
        let iPhone = CameraInfo(
            uniqueID: "I", name: "Anna's iPhone Camera", isDefault: false, isVirtual: false, isContinuity: true,
            formats: [CameraFormat(size: FrameSize(width: 1920, height: 1080), maxFramesPerSecond: 30)])
        let real = WhatWillBeRecorded(settings: .defaults, screens: .success([]), audioInputs: .success([]), cameras: [iPhone], outputFolder: nil)
        #expect(real.cameraRows.map(\.cells) == [["Anna's iPhone Camera (Continuity Camera)", "", "", "-", "-"]])
        var all = Settings.defaults
        all.auto = false
        all.cameraMode = .allCameras
        let allShown = WhatWillBeRecorded(settings: all, screens: .success([]), audioInputs: .success([]), cameras: [iPhone], outputFolder: nil)
        #expect(allShown.cameraRows.map(\.isRecorded) == [true])
    }

    /// macOS grants the Camera permission per app: denied, no camera is recorded, and each the mode would record says why (D74).
    @Test func underADeniedCameraPermissionEachCameraTheModeWouldRecordSaysSo() {
        var facts = ReadyCheckFacts(
            screenRecording: .granted, microphoneGranted: true, screens: .success(DesignExample.screens),
            audioInputs: .success(DesignExample.audioInputs), outputFolder: .usable(.bytes(100_000_000_000)),
            cameraGranted: false, cameras: [Self.builtInCamera, Self.obs])
        let denied = WhatWillBeRecorded(settings: .defaults, facts: facts)
        #expect(denied.cameraRows.map(\.cells) == [
            ["FaceTime HD Camera (default) (no Camera permission)", "", "", "-", "-"],
            ["OBS Virtual Camera (virtual)", "", "", "-", "-"],
        ])
        #expect(denied.cameraRows.map(\.isRecorded) == [false, false])
        facts.cameras = []
        #expect(denied.total == WhatWillBeRecorded(settings: .defaults, facts: facts).total)
        let listed = WhatWillBeRecorded(
            settings: .defaults, screens: .success([]), audioInputs: .success([]), cameras: [Self.builtInCamera],
            cameraPermissionDenied: true, outputFolder: nil)
        #expect(listed.cameraRows.map(\.cells) == [["FaceTime HD Camera (default) (no Camera permission)", "", "", "-", "-"]])
    }

    @Test func aSuspendedCameraIsNotRecordedAndSaysSo() {
        var suspended = Self.builtInCamera
        suspended.isSuspended = true
        let section = WhatWillBeRecorded(
            settings: .defaults, screens: .success([]), audioInputs: .success([]), cameras: [suspended], outputFolder: nil)
        #expect(section.cameraRows.map(\.cells) == [["FaceTime HD Camera (default) (suspended)", "", "", "-", "-"]])
    }

    @Test func anInputNotRecordedKeepsItsNamesColumnAndSaysWhy() {
        var settings = Settings.defaults
        let blackHole = AudioInputInfo(name: "BlackHole 2ch", channelCount: 2, isDefault: false, transport: .virtual, uid: "BH")
        let section = WhatWillBeRecorded(
            settings: settings, screens: .success(DesignExample.screens),
            audioInputs: .success(DesignExample.audioInputs + [blackHole, Self.airPods]), outputFolder: nil)
        #expect(section.text.contains("\n            BlackHole 2ch (virtual)"))
        #expect(section.text.contains("\n            AirPods (Bluetooth)"))
        #expect(section.text.contains("  Audio 1 - MacBook Pro Microphone (default)"))
        #expect(section.audio.first { $0.name == "BlackHole 2ch (virtual)" }?.gigabytesPerHour == "-")
        settings.systemAudio = false
        #expect(WhatWillBeRecorded(settings: settings, screens: .success([]), audioInputs: .success([]), outputFolder: nil)
            .text.contains("\n            System audio"))
    }

    @Test func theTextShowsErrorsInPlaceOfTheirTables() {
        let broken = section(screens: .failure(DeviceReadError("no screen")), audioInputsError: DeviceReadError("no list"))
        #expect(broken.text.contains("  The screens cannot be read: no screen\n"))
        #expect(broken.text.contains("  The audio inputs cannot be read: no list\n"))
        #expect(broken.text.contains("Audio 0 - System"))
        #expect(!broken.text.contains("Total"))
    }

    @Test func theTextIsMadeFromTheSameDataAsTheWindow() {
        let facts = ReadyCheckFacts(
            screenRecording: .granted, microphoneGranted: true, screens: .success(DesignExample.screens),
            audioInputs: .success(DesignExample.audioInputs), outputFolder: Self.designFolder)
        #expect(WhatWillBeRecorded(settings: .defaults, facts: facts) == defaultSection)
    }

    @Test func systemAudioOffIsNotRecorded() {
        #expect(section { $0.systemAudio = false }.audio.last?.withoutDetails
            == .init(source: .systemAudio(isRecorded: false), channels: "stereo", isRecorded: false, gigabytesPerHour: "-"))
        #expect(section { $0.systemAudio = false }.audioRows.last?.cells[0] == "System audio")
    }

    /// With the system audio off its row goes with the others not recorded, at the end, aligned like them.
    @Test func theSystemAudioOffIsAfterTheRecordedRowsAndAlignedLikeTheOthersNotRecorded() {
        let off = section({ $0.audioMode = .wired; $0.systemAudio = false }, audioInputs: DesignExample.audioInputs + [Self.virtualInput])
        #expect(off.audioRows.map { $0.source?.number } == [1, 2, nil, nil])
        #expect(off.audioRows.compactMap { $0.source?.text }.suffix(2) == ["Loopback (virtual)", "System audio"])
        #expect(off.text.contains("\n            Loopback (virtual)"))
        #expect(off.text.contains("\n            System audio"))
        #expect(!off.text.contains("System audio ("))
    }

    @Test(arguments: [nil, OutputFolderProbe.unusable("gone"), .usable(.unreadable("no such volume"))])
    func withoutTheFreeSpaceTheTotalLeavesItOut(outputFolder: OutputFolderProbe?) {
        #expect(section(outputFolder: outputFolder).total == .init(gigabytesPerHour: "2.2", need: "2 hours need 4.3 GB."))
    }

    @Test func oneHourNeedsItsShare() {
        #expect(section { $0.requiredRecordingHours = 1 }.total?.need == "1 hour needs 2.2 GB, 3.1 GB free.")
    }

    @Test func aHugeRequiredRecordingTimeIsNamedWithoutCrashing() {
        #expect(section { $0.requiredRecordingHours = 1e20 }.total?.need.contains("1e+20 hours") == true)
    }

    @Test func theOutputFolderIsAsSet() {
        #expect(section { $0.outputFolder = "/Volumes/Data/Recordings" }.outputFolder
            == "Files go to /Volumes/Data/Recordings")
    }

    @Test func unreadableScreensShowTheErrorInPlaceOfTheirTableAndNoTotal() {
        let broken = section(screens: .failure(DeviceReadError("the screen X does not report its screen mode")))
        #expect(broken.screensError == "The screens cannot be read: the screen X does not report its screen mode")
        #expect(broken.screens.isEmpty)
        #expect(broken.audio == section().audio)
        #expect(broken.total == nil)
    }

    private static func unreadable(isDefault: Bool) -> AudioInputInfo {
        AudioInputInfo(name: "X", channelCount: .failure(DeviceReadError("no format")), isDefault: isDefault, uid: "X")
    }

    @Test func anUnreadableInputThatIsNotRecordedIsARowAndKeepsTheTotal() {
        let withUnreadable = section(audioInputs: DesignExample.audioInputs + [Self.unreadable(isDefault: false)])
        #expect(withUnreadable.audio[3].withoutDetails
            == .init(source: .audioInput(nil, name: "X"), channels: "cannot be read", isRecorded: false, gigabytesPerHour: "-",
                   readError: "no format"))
        #expect(withUnreadable.screens == section().screens)
        #expect(withUnreadable.total == section().total)
    }

    @Test func anUnreadableRecordedInputLeavesTheTotalOut() {
        let broken = section(audioInputs: [Self.unreadable(isDefault: true)])
        #expect(broken.audio[1].withoutDetails
            == .init(source: .audioInput(1, name: "X (default)"), channels: "cannot be read", isRecorded: true, gigabytesPerHour: "?",
                   readError: "no format"))
        #expect(broken.screens == section().screens)
        #expect(broken.total == nil)
    }

    @Test func anUnreadableListOfAudioInputsIsSaidAndLeavesTheTotalOut() {
        let broken = section(audioInputsError: DeviceReadError("no list"))
        #expect(broken.audioError == "The audio inputs cannot be read: no list")
        #expect(broken.audio.map(\.source.text) == ["Audio 0 - System"])
        #expect(broken.screens == section().screens)
        #expect(broken.total == nil)
    }

    @Test func audioModeNoneKeepsTheTotalWithoutTheListOfAudioInputs() {
        let broken = section({ $0.audioMode = .none }, audioInputsError: DeviceReadError("no list"))
        #expect(broken.audioError == "The audio inputs cannot be read: no list")
        #expect(broken.total == section({ $0.audioMode = .none }).total)
    }

    // Audio only: the recording resolution None.

    private var audioOnly: WhatWillBeRecorded { section { $0.resolution = RecordingResolution.none } }

    @Test func atTheResolutionNoneTheSettingsLineSaysThatNoScreenIsRecorded() {
        #expect(audioOnly.settingsLine
            == "Settings: resolution None (no screen and no camera is recorded), audio mode Default microphone (only the default microphone is recorded), camera mode All real, system audio on, limit cameras on")
        #expect(section { $0.resolution = .none; $0.audioMode = .wired }.settingsLine
            == "Settings: resolution None (no screen and no camera is recorded), audio mode Wired, camera mode All real, system audio on, limit cameras on")
    }

    /// The screens are rows not recorded, without a number, Records at and GB/h max; the total is the audio files'.
    @Test func atTheResolutionNoneTheScreensAreRowsNotRecordedAndTheTotalIsTheAudios() {
        #expect(audioOnly.screenRows.map(\.withoutDetails) == [
            .init(source: .screen(nil, name: "Built-in Retina Display"), values: ["1728×1117", "3456×2234", "-", "-"], isRecorded: false),
            .init(source: .screen(nil, name: "LG HDR 4K"), values: ["3840×2160", "3840×2160", "-", "-"], isRecorded: false),
        ])
        #expect(audioOnly.audio == section().audio)
        #expect(audioOnly.total == .init(gigabytesPerHour: "0.1", need: "2 hours need 0.3 GB, 3.1 GB free."))
    }

    @Test func atTheResolutionNoneUnreadableScreensKeepTheTotal() {
        let broken = section({ $0.resolution = RecordingResolution.none }, screens: .failure(DeviceReadError("no screen")))
        #expect(broken.screensError == "The screens cannot be read: no screen")
        #expect(broken.total == audioOnly.total)
    }

    /// A screen not recorded keeps its name's column, the `Screen <n> - ` part blank, as an audio source not recorded does.
    @Test func atTheResolutionNoneTheTextKeepsTheScreensNamesColumn() {
        #expect(section({ $0.resolution = RecordingResolution.none }, audioInputs: []).text == """
            What will be recorded
              Settings: resolution None (no screen and no camera is recorded), audio mode Default microphone (only the default microphone is recorded), camera mode All real, system audio on, limit cameras on
              Source                              Looks like  Drawn at   Records at  GB/h max
              ───────────────────────────────────────────────────────────────────────────────
                         Built-in Retina Display  1728×1117   3456×2234  -                  -
                         LG HDR 4K                3840×2160   3840×2160  -                  -
              ───────────────────────────────────────────────────────────────────────────────
              Audio 0 - System                                           stereo           0.1
              ───────────────────────────────────────────────────────────────────────────────
              Total                                                                       0.1
              2 hours need 0.2 GB, 3.1 GB free.
              Files go to ~/Movies/Multi Screen Recorder

            """)
    }
}

/// The table's data without the mouse-over texts, which `SourceDetailsTests` checks, and the audio inputs' UIDs, which
/// the calibration levels test.
extension WhatWillBeRecorded {
    var withoutDetails: Self {
        var shown = self
        shown.screens = screens.map { var screen = $0; screen.details = ""; return screen }
        shown.cameras = cameras.map { var camera = $0; camera.details = ""; return camera }
        shown.audio = audio.map(\.withoutDetails)
        return shown
    }
}

extension WhatWillBeRecorded.Audio {
    var withoutDetails: Self { var audio = self; audio.details = ""; audio.uid = nil; return audio }
}

extension WhatWillBeRecorded.Row {
    var withoutDetails: Self { var row = self; row.details = ""; return row }
}
