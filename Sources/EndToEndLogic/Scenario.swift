import Foundation

/// A width and height in points.
public struct ScreenSize: Sendable, Equatable, CustomStringConvertible {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// "1280x720", as the device helper's command line takes it.
    public init?(_ text: String) {
        guard let match = text.wholeMatch(of: /(\d+)x(\d+)/), let width = Int(match.1), let height = Int(match.2),
              width > 0, height > 0 else { return nil }
        self.init(width: width, height: height)
    }

    public var description: String { "\(width)x\(height)" }
}

/// A virtual screen the device helper makes: its identity (the tests'
/// vendor and product with this serial number, so macOS gives it the same
/// UUID every time), its name (display text only) and its modes, at 1x: the size it looks like first,
/// and the sizes it can be switched to. macOS keeps a mode per identity
/// (tried 2026-11-19): a screen made again with the same identity comes
/// back at the size it first had, whatever its modes, so a size change is a
/// mode switch, never a replacement.
public struct VirtualScreenSpec: Sendable, Equatable {
    /// The tests' identities: macOS keeps an arrangement and a colour
    /// profile per identity, so they are few and fixed.
    public static let vendorID: UInt32 = 0x4D53
    public static let productID: UInt32 = 0x5254

    public var serialNumber: UInt32
    /// The name macOS shows and the recorder reads; a realistic monitor name.
    public var name: String
    /// Its modes; it starts at the first.
    public var sizes: [ScreenSize]

    public init(serialNumber: UInt32, name: String, sizes: [ScreenSize]) {
        self.serialNumber = serialNumber
        self.name = name
        self.sizes = sizes
    }
}

/// A named scenario: a recording, timed events while it runs, how it stops,
/// and the assertions that follow (docs/design/end-to-end-tests.md).
public struct Scenario: Sendable {
    public enum Event: Sendable, Equatable {
        case connectScreen(VirtualScreenSpec)
        /// A mode switch through the public interface, to one of its sizes.
        case switchScreenMode(serialNumber: UInt32, to: ScreenSize)
        case disconnectScreen(serialNumber: UInt32)
        /// Something the driver does to the test camera.
        case camera(CameraAction)
    }

    public enum Stop: Sendable, Equatable {
        /// `msr record --duration` ends it.
        case duration
        /// SIGINT, as Ctrl-C in a terminal.
        case interrupt
        /// `kill -9`.
        case kill
    }

    public var name: String
    public var summary: String
    /// `msr record`'s flags besides `--output-folder` and `--duration`.
    public var flags: [String]
    /// Recorded with `msr --debug`, so its `msr.err` keeps the recorder's detail lines.
    public var debug: Bool
    /// The settings the manifest must name for these flags.
    public var settings: ManifestExpectation.Settings
    /// Whether the driver plays the test tone into the loopback device, the default microphone for the run.
    public var playsTone: Bool
    /// The events, at seconds after the recording started.
    public var events: [(at: Double, event: Event)]
    public var stop: Stop
    /// When it stops, in seconds after the recording started.
    public var stopAt: Double
    /// How the driver holds the test camera it feeds from the start; nil: it does not feed it, and the camera sends
    /// its own moving pattern.
    public var feedsCameraHeld: CameraHolding?
    /// Whether every frame of the test camera's file shows the next feed frame's number (`FrameCounter`).
    public var checksCameraCounter: Bool
    /// The calibration runs before the recording, if any (docs/design/end-to-end-tests.md, "The calibration scenarios").
    public var calibrates: Calibrates?

    public enum Calibrates: Sendable, Equatable {
        /// Two runs, clean (two to four with the extra runs of `wantsAnExtraRun`), then the recording on full calibration, a flash and a click lined up
        /// (one to three with the extra recordings of `wantsAnExtraRecording`).
        case thenRecords
        /// A clean run and this many more, each with a scene effect and a microphone effect; no recording.
        case fuzz(runs: Int)

        /// The number of the run every scenario starts with, the clean one (`Driver.calibrationRuns` builds it first).
        public static let cleanRunNumber = 0

        /// Whether an extra calibration run is made before the recording: its last run's microphone was skipped for a
        /// reason an extra run may cure (`RigSkip`; a tap that heard none of the run's tones or a relay that copied no sound is a failure,
        /// never a skip), nothing has failed, and fewer than `EndToEndValues.extraCalibrationRuns` were made. Each is judged like any run; if the last is still skipped, the recording's checks stay unjudged
        /// and fail as too few judged.
        public func wantsAnExtraRun(lastMicrophoneSkip: RigSkip?, extraRuns: Int, failed: Bool) -> Bool {
            guard case .thenRecords = self, !failed, lastMicrophoneSkip != nil else { return false }
            return extraRuns < EndToEndValues.extraCalibrationRuns
        }

        /// Whether the recording is made again: its click line-up was skipped on the rig's own evidence during or just before it, and
        /// the failures that left (too few judged, `rigSkippedFailures`) are all that failed; fewer than
        /// `EndToEndValues.extraRecordings` were made. Each is judged like the first, with the same calibration.
        public func wantsAnExtraRecording(rigSkippedFailures: [String]?, failures: [String], extraRecordings: Int) -> Bool {
            guard case .thenRecords = self, let rigSkippedFailures, !failures.isEmpty, Set(failures).isSubset(of: rigSkippedFailures) else { return false }
            return extraRecordings < EndToEndValues.extraRecordings
        }

        /// Whether a refused value fails the run: always when the recording needs it, in the fuzz only on its clean run.
        public func failsOnRefusal(runNumber: Int) -> Bool {
            switch self {
            case .thenRecords: true
            case .fuzz: runNumber == Self.cleanRunNumber
            }
        }
    }

    public init(name: String, summary: String, flags: [String], debug: Bool = false, settings: ManifestExpectation.Settings,
                playsTone: Bool = false, events: [(at: Double, event: Event)] = [], stop: Stop, stopAt: Double,
                feedsCameraHeld: CameraHolding? = nil, checksCameraCounter: Bool = false, calibrates: Calibrates? = nil) {
        self.name = name
        self.summary = summary
        self.flags = flags
        self.debug = debug
        self.settings = settings
        self.playsTone = playsTone
        self.events = events
        self.stop = stop
        self.stopAt = stopAt
        self.feedsCameraHeld = feedsCameraHeld
        self.checksCameraCounter = checksCameraCounter
        self.calibrates = calibrates
    }

    /// When a recording ended by its duration stopped, in seconds after its start: `msr record --duration` counts from
    /// the common start (D94), which the earliest file in `recording.json` starts at, its first tick at or after it; nil
    /// without a file.
    public func stoppedByItsDuration(manifest: JSONValue) -> Double? {
        let starts = ["files", "audioFiles"].flatMap { manifest[$0]?.array ?? [] }.compactMap { $0["start"]?.number }
        return starts.min().map { $0 + stopAt }
    }

    /// How long after its stop a recording stopped by a signal ends by its
    /// own `--duration`, should the driver have been killed before sending it.
    public static let ceilingMargin = 120.0

    /// `msr record`'s arguments, `--debug` before the command: every recording has a duration, the stop
    /// itself or a ceiling past the stop.
    public func arguments(outputFolder: String) -> [String] {
        let duration = stop == .duration ? stopAt : stopAt + Self.ceilingMargin
        return (debug ? ["--debug"] : []) + ["record", "--output-folder", outputFolder] + flags + ["--duration", "\(Int(duration))s"]
    }
}

extension Scenario {
    static let auto = ManifestExpectation.Settings(resolution: "native", audioMode: "wired", systemAudio: true)
    static let screen = VirtualScreenSpec(
        serialNumber: 101, name: "Portable Monitor", sizes: [ScreenSize(width: 1280, height: 720), ScreenSize(width: 1600, height: 900)])
    /// The virtual screens connected while `msr record` runs for the status window's capture, so the
    /// window shows several screens: the last one disconnects and comes back, so its file count is 2.
    /// Times in seconds after the recording started; identities of their own, one size each.
    public static let statusWindowScreenEvents: [(at: Double, event: Event)] = {
        let wide = VirtualScreenSpec(serialNumber: 201, name: "Desk Monitor", sizes: [ScreenSize(width: 1600, height: 900)])
        let small = VirtualScreenSpec(serialNumber: 202, name: "Portable Monitor", sizes: [ScreenSize(width: 1280, height: 720)])
        return [
            (at: 1, event: .connectScreen(wide)),
            (at: 2, event: .connectScreen(small)),
            (at: 5, event: .disconnectScreen(serialNumber: small.serialNumber)),
            (at: 7, event: .connectScreen(small)),
        ]
    }()
    /// How often the stress scenario switches the screen's mode.
    static let stressSwitches = 10
    static let fixedFlags = ["--resolution", "1080p", "--audio-mode", "all-inputs"]
    /// The tone scenarios record only the default microphone, which the driver makes the loopback device: the
    /// anchor is the first input whose file starts, a race between the VM's two inputs (D80).
    static let toneFlags = ["--resolution", "1080p", "--audio-mode", "default-microphone"]

    /// The calibration scenarios record every input, the loopback device the audio relay plays into among them.
    static let calibrationFlags = ["--audio-mode", "all-inputs"]
    static let calibrationSettings = ManifestExpectation.Settings(resolution: "native", audioMode: "all-inputs", systemAudio: true)

    /// The stress scenario: its events built step by step, so no type inference has to solve them at once.
    static let stress: Scenario = {
        let firstSwitch: Double = 5
        let switchSpacing: Double = 2
        var events: [(at: Double, event: Event)] = [(at: 2, event: .connectScreen(screen))]
        for index in 0..<stressSwitches {
            let at: Double = firstSwitch + Double(index) * switchSpacing
            let size: ScreenSize = screen.sizes[(index + 1) % 2]
            events.append((at: at, event: .switchScreenMode(serialNumber: screen.serialNumber, to: size)))
        }
        let lastSwitch: Double = firstSwitch + Double(stressSwitches - 1) * switchSpacing
        events.append((at: lastSwitch + 3, event: .disconnectScreen(serialNumber: screen.serialNumber)))
        return Scenario(
            name: "virtual-screen-stress",
            summary: "a virtual screen connected, its mode switched ten times about 2 s apart, and disconnected",
            flags: fixedFlags + ["--system-audio", "off"], debug: true,
            settings: .init(resolution: "1080p", audioMode: "all-inputs", systemAudio: false),
            events: events, stop: .interrupt, stopAt: lastSwitch + 6)
    }()

    /// The named scenarios, the regression suite, in the order they run.
    public static let named: [Scenario] = [
        Scenario(
            name: "plain-recording", summary: "a recording in auto mode, ended by its duration",
            flags: [], settings: auto, stop: .duration, stopAt: 8),
        Scenario(
            name: "virtual-screen",
            summary: "a virtual screen connected, its mode switched there and back, and disconnected",
            flags: fixedFlags + ["--system-audio", "off"], debug: true,
            settings: .init(resolution: "1080p", audioMode: "all-inputs", systemAudio: false),
            events: [
                (2, .connectScreen(screen)),
                (6, .switchScreenMode(serialNumber: screen.serialNumber, to: screen.sizes[1])),
                (10, .switchScreenMode(serialNumber: screen.serialNumber, to: screen.sizes[0])),
                (14, .disconnectScreen(serialNumber: screen.serialNumber)),
            ],
            stop: .interrupt, stopAt: 17),
        stress,
        Scenario(
            name: "tone", summary: "the test tone in the loopback device: level, silent stretches, timing by timecode",
            flags: toneFlags + ["--system-audio", "off"],
            settings: .init(resolution: "1080p", audioMode: "default-microphone", systemAudio: false),
            playsTone: true, stop: .interrupt, stopAt: 10),
        Scenario(
            name: "system-audio", summary: "the system audio recorded beside the test tone",
            flags: toneFlags + ["--system-audio", "on"],
            settings: .init(resolution: "1080p", audioMode: "default-microphone", systemAudio: true),
            playsTone: true, stop: .interrupt, stopAt: 10),
        Scenario(
            name: "stop-by-ctrl-c", summary: "Ctrl-C (SIGINT) finalizes the recording",
            flags: [], settings: auto, stop: .interrupt, stopAt: 6),
        Scenario(
            name: "stop-by-kill", summary: "kill -9 leaves every file readable up to its last fragment",
            flags: [], settings: auto, stop: .kill, stopAt: 7),
        Scenario(
            name: "camera", summary: "the test camera fed the screen, frames held back 0.3 s once: 30 frames a second, none repeated or missing",
            flags: [], settings: auto, events: [(5, .camera(.holdBack(seconds: 0.3)))], stop: .interrupt, stopAt: 12,
            feedsCameraHeld: .landscape, checksCameraCounter: true),
        Scenario(
            name: "camera-all", summary: "the camera mode All records the test camera's virtual device too",
            flags: ["--camera-mode", "all-cameras"],
            settings: .init(resolution: "native", audioMode: "wired", systemAudio: true, cameraMode: "all-cameras"),
            stop: .interrupt, stopAt: 8),
        Scenario(
            name: "camera-comes-and-goes", summary: "the test camera vanishes for 3 s and comes back held portrait",
            flags: [], settings: auto,
            events: [(4, .camera(.vanish(VanishRequest(milliseconds: 3000, reappearsHeld: .portrait))))], stop: .interrupt, stopAt: 16,
            feedsCameraHeld: .landscape),
        Scenario(
            name: "camera-portrait", summary: "the test camera held portrait from the start, turned to landscape while recording (D76)",
            flags: [], settings: auto, events: [(5, .camera(.turn(to: .landscape)))], stop: .interrupt, stopAt: 18,
            feedsCameraHeld: .portrait),
        Scenario(
            name: "camera-stall", summary: "the test camera sends no frame for 3 s, later for 12 s",
            flags: [], settings: auto,
            events: [(4, .camera(.stall(seconds: 3))), (10, .camera(.stall(seconds: 12)))], stop: .interrupt, stopAt: 30,
            feedsCameraHeld: .landscape),
        Scenario(
            name: "camera-taken-over", summary: "another app opens the test camera in its other format while it records",
            flags: [], settings: auto, events: [(4, .camera(.takeOver))], stop: .interrupt, stopAt: 10,
            feedsCameraHeld: .landscape),
        Scenario(
            name: "calibration",
            summary: "msr calibrate measures the test camera's picture delay and the audio relay's delay; a recording on full calibration lines up a flash and a click",
            flags: calibrationFlags, settings: calibrationSettings, stop: .interrupt, stopAt: 12,
            feedsCameraHeld: .landscape, calibrates: .thenRecords),
        Scenario(
            name: "calibration-fuzz",
            summary: "msr calibrate under scene and microphone effects: each value right or refused, never wrong",
            flags: calibrationFlags, settings: calibrationSettings, stop: .interrupt, stopAt: 0,
            feedsCameraHeld: .landscape, calibrates: .fuzz(runs: EndToEndValues.calibrationFuzzRuns)),
    ]
}

/// An event as it happened: when the driver asked for it and when it saw
/// it done, in seconds after the recording started, and for a virtual
/// screen its UUID.
public struct HappenedEvent: Sendable, Equatable {
    public var times: ChangeTimes
    public var event: Scenario.Event
    public var screenUUID: String?

    public init(times: ChangeTimes, event: Scenario.Event, screenUUID: String? = nil) {
        self.times = times
        self.event = event
        self.screenUUID = screenUUID
    }
}

extension Scenario {
    /// The virtual screens' files and events the manifest must list, from
    /// what happened, each tied to the change that brings it. A connected
    /// screen's file starts after the settle time; at a mode switch the
    /// screen's file ends and one at the new frame size starts after the
    /// settle time, when `screen frame size changed` is written (recorder.md,
    /// "Screen identity" and the screen tracker).
    public static func virtualScreenExpectation(_ happened: [HappenedEvent])
        -> (files: [ManifestExpectation.VirtualScreenFile], events: [ManifestExpectation.VirtualScreenEvent])
    {
        var files: [ManifestExpectation.VirtualScreenFile] = []
        var events: [ManifestExpectation.VirtualScreenEvent] = []
        var open: [UInt32: Int] = [:]
        for event in happened {
            switch event.event {
            case .connectScreen(let spec):
                open[spec.serialNumber] = files.count
                files.append(.init(screenUUID: event.screenUUID ?? "?", frameSize: [spec.sizes[0].width, spec.sizes[0].height],
                                   startedBy: event.times, noticedBy: events.count, endedBy: nil))
                events.append(.init(event: "screen connected", expected: .init(change: event.times, kind: .immediate)))
            case .switchScreenMode(let serialNumber, let size):
                guard let index = open[serialNumber] else { continue }
                files[index].endedBy = .init(change: event.times, kind: .settled)
                open[serialNumber] = files.count
                files.append(.init(screenUUID: files[index].screenUUID, frameSize: [size.width, size.height],
                                   startedBy: event.times, noticedBy: nil, endedBy: nil))
                events.append(.init(event: "screen frame size changed", expected: .init(change: event.times, kind: .settled)))
            case .disconnectScreen(let serialNumber):
                if let index = open.removeValue(forKey: serialNumber) {
                    files[index].endedBy = .init(change: event.times, kind: .immediate)
                }
                events.append(.init(event: "screen disconnected", expected: .init(change: event.times, kind: .immediate)))
            case .camera:
                break
            }
        }
        return (files, events)
    }
}

/// What a calibration run's audio relay and marks let be done with its microphone (docs/design/vm-test-devices.md,
/// "Rig-skipped microphone, extra runs"). A relay that copied no sound fails first: a deaf tap hears neither the marks nor
/// the tones, and only the recorder's own files could show `msr calibrate` played them.
public enum MicrophoneRunEvidence: Sendable, Equatable {
    case judged
    case copiedNoSound
    case skipped(RigSkip)

    public static func of(tapOffsetMeasured: Bool, copiedAnySound: Bool, relayDelayMeasured: Bool) -> MicrophoneRunEvidence {
        if tapOffsetMeasured, relayDelayMeasured { return .judged }
        if !copiedAnySound { return .copiedNoSound }
        return .skipped(tapOffsetMeasured ? .relayDelayVaried : .marksUnheard)
    }
}

/// Why a calibration run's microphone was not judged on the rig's own evidence: the reasons an extra run may cure.
public enum RigSkip: Sendable, Equatable {
    /// A tone of the system audio file shifted and the relay's stamps or the tap offset moved too (`AudioShift.rigMoved`).
    case audioShifted
    /// The relay's delay varied between the sounds it copied.
    case relayDelayVaried
    /// The relay's tap did not hear the marks before the run alike, so the run has no tap offset: the rig alone
    /// plays and hears the marks, before `msr calibrate` starts.
    case marksUnheard
}
