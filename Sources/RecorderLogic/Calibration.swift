import Foundation

/// The delays a calibration run measured against the host clock (D94),
/// kept in the calibration file beside the settings: each camera's
/// picture delay per format, each microphone's audio input delay and the
/// system audio delay. Their age is ignored.
public struct Calibration: Codable, Equatable, Sendable {
    public struct Camera: Codable, Equatable, Sendable {
        /// AVFoundation's unique ID of the camera.
        public var uniqueID: String
        public var name: String
        /// The format it was measured in, as `CameraFormat.description`: its size says its orientation.
        public var format: String
        /// Seconds its picture comes later than the host clock says.
        public var pictureDelay: Double
        /// The day it was measured, "2026-12-02".
        public var measured: String

        public init(uniqueID: String, name: String, format: String, pictureDelay: Double, measured: String) {
            self.uniqueID = uniqueID
            self.name = name
            self.format = format
            self.pictureDelay = pictureDelay
            self.measured = measured
        }
    }

    public struct Microphone: Codable, Equatable, Sendable {
        /// Core Audio's unique ID of the audio input.
        public var uid: String
        public var name: String
        /// Seconds its sound comes later than the host clock says; nil for an input that is not measurable.
        public var audioInputDelay: Double?
        /// False for an input the last run heard no calibration tone from, as a dock's line-in with nothing playing
        /// into it: it has no delay and does not count against full calibration (`"measurable": false` in the file).
        public var measurable: Bool
        /// The day it was measured, or the day the run heard nothing from it.
        public var measured: String

        public init(uid: String, name: String, audioInputDelay: Double, measured: String) {
            self.uid = uid
            self.name = name
            self.audioInputDelay = audioInputDelay
            measurable = true
            self.measured = measured
        }

        /// An input the run heard no calibration tone from.
        public static func notMeasurable(uid: String, name: String, measured: String) -> Microphone {
            Microphone(uid: uid, name: name, audioInputDelay: nil, measurable: false, measured: measured)
        }

        private init(uid: String, name: String, audioInputDelay: Double?, measurable: Bool, measured: String) {
            self.uid = uid
            self.name = name
            self.audioInputDelay = audioInputDelay
            self.measurable = measurable
            self.measured = measured
        }

        private enum CodingKeys: String, CodingKey { case uid, name, audioInputDelay, measurable, measured }

        /// An entry without `measurable` is measurable and has its delay; a not measurable one has none, whatever it says.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            uid = try container.decode(String.self, forKey: .uid)
            name = try container.decode(String.self, forKey: .name)
            measurable = try container.decodeIfPresent(Bool.self, forKey: .measurable) ?? true
            audioInputDelay = measurable ? try container.decode(Double.self, forKey: .audioInputDelay) : nil
            measured = try container.decode(String.self, forKey: .measured)
        }

        /// `measurable` is written only when false.
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(uid, forKey: .uid)
            try container.encode(name, forKey: .name)
            try container.encodeIfPresent(audioInputDelay, forKey: .audioInputDelay)
            if !measurable { try container.encode(false, forKey: .measurable) }
            try container.encode(measured, forKey: .measured)
        }
    }

    /// The system audio's calibration: the system audio delay, measured against the screens.
    public struct SystemAudio: Codable, Equatable, Sendable {
        /// Seconds its sound comes later than the screens' pictures; negative when earlier.
        public var delay: Double
        public var measured: String

        public init(delay: Double, measured: String) {
            self.delay = delay
            self.measured = measured
        }
    }

    /// A recorded source's calibration level (glossary): on full calibration when its value is in the calibration file and
    /// applied, else on basic sync.
    public enum Level: Equatable, Sendable {
        /// `value` as a line says it, "picture delay 184 ms", and the day it was measured.
        case full(value: String, measured: String)
        /// A camera measured in another format: an earlier value of the camera, not applied.
        case setupChanged(format: String)
        case basic
        /// An audio input the last calibration run heard no calibration tone from: not measurable, so it does not
        /// count against full calibration.
        case heardNothing

        public var isFull: Bool { if case .full = self { true } else { false } }

        /// "full calibration (picture delay 184 ms, measured 2026-12-03)" or "basic sync".
        public var text: String {
            switch self {
            case .full(let value, let measured): "full calibration (\(value), measured \(measured))"
            case .setupChanged(let format): "basic sync (measured in \(format), calibrate again)"
            case .basic: "basic sync"
            case .heardNothing: "basic sync (the last calibration heard nothing from it)"
            }
        }

        /// A mouse-over line's end, short enough for one tooltip line: "full, 184 ms", "basic sync".
        public var shortText: String {
            switch self {
            case .full(let value, _): "full, \(value.components(separatedBy: "delay ").last ?? value)"
            case .setupChanged: "basic sync, format changed"
            case .basic: "basic sync"
            case .heardNothing: "basic sync, heard nothing"
            }
        }
    }

    /// The first line of the start window's calibration button's mouse-over.
    public static let buttonHelp = "Basic sync is on. Full calibration lines up audio and video for optimum lip sync."

    /// What the start window's button and the summary line of `msr list` and `msr check` say about the sources recorded.
    public enum Summary: Equatable, Sendable {
        /// No source is on full calibration and at least one never was, or every source heard nothing.
        case basic
        /// Some are, some never were.
        case partlyFull
        /// None never was, but a camera's setup changed since its calibration.
        case setupChanged
        /// Every source a calibration run can measure is.
        case full

        /// Nil when no source is recorded. A source that heard nothing is not counted, unless nothing else is recorded.
        public init?(of levels: [Level]) {
            guard !levels.isEmpty else { return nil }
            let counted = levels.filter { $0 != .heardNothing }
            guard !counted.isEmpty else { self = .basic; return }
            let full = counted.filter(\.isFull).count
            if full == counted.count {
                self = .full
            } else if counted.contains(.basic) {
                self = full == 0 ? .basic : .partlyFull
            } else {
                self = .setupChanged
            }
        }
    }

    public var cameras: [Camera]
    public var microphones: [Microphone]
    /// Nil when the system audio is not calibrated.
    public var systemAudio: SystemAudio?

    public init(cameras: [Camera] = [], microphones: [Microphone] = [], systemAudio: SystemAudio? = nil) {
        self.cameras = cameras
        self.microphones = microphones
        self.systemAudio = systemAudio
    }

    /// What a calibration file gave: the entries that decode and are in range, and a note for each one dropped.
    public struct Read: Equatable, Sendable {
        public var calibration: Calibration
        public var notes: [String]
        /// Top-level entries this version does not know: the file layer names them when it cleans the file.
        public var unknownKeys: [String]
        /// The file on disk still holds what was damaged: it could not be set aside, so it must not be overwritten.
        public var damagedOriginalRemains: Bool

        public init(calibration: Calibration, notes: [String], unknownKeys: [String] = [], damagedOriginalRemains: Bool = false) {
            self.calibration = calibration
            self.notes = notes
            self.unknownKeys = unknownKeys
            self.damagedOriginalRemains = damagedOriginalRemains
        }
    }

    /// Keeps every entry that decodes and is in its range: a recording applies it as read. Throws when the content is
    /// no calibration object at all.
    public static func read(json: Data) throws -> Read {
        let stored = try JSONDecoder().decode(Stored.self, from: json)
        var notes: [String] = []
        /// The value as written, so one just outside a range never reads as inside it.
        func keep<Entry: Decodable>(
            _ entry: LossyEntry<Entry>, kind: String, delay: (Entry) -> Double?, what: String, range: ClosedRange<Double>
        ) -> Entry? {
            let called = entry.name ?? kind
            guard let value = entry.value else {
                notes.append("Calibration of \(called) dropped: \(entry.reason ?? "it cannot be read"); calibrate again")
                return nil
            }
            guard let seconds = delay(value), !range.contains(seconds) else { return value }
            let bounds = "\(Int((range.lowerBound * 1000).rounded())) to \(Int((range.upperBound * 1000).rounded())) ms"
            notes.append("Calibration of \(called) dropped: its \(what) \(seconds) s is not \(bounds); calibrate again")
            return nil
        }
        /// A list of the wrong type is dropped alone.
        func entries<Entry>(_ list: LossyEntry<[LossyEntry<Entry>]>?, called: String) -> [LossyEntry<Entry>] {
            guard let list else { return [] }
            guard let value = list.value else {
                notes.append("Calibration of \(called) dropped: \(list.reason ?? "it cannot be read"); calibrate again")
                return []
            }
            return value
        }
        let cameras = entries(stored.cameras, called: "the cameras").compactMap {
            keep($0, kind: "a camera", delay: { $0.pictureDelay }, what: "picture delay", range: pictureDelays)
        }
        let microphones = entries(stored.microphones, called: "the microphones").compactMap {
            keep($0, kind: "a microphone", delay: { $0.audioInputDelay }, what: "audio input delay", range: audioInputDelays)
        }
        let systemAudio = stored.systemAudio.flatMap {
            keep($0, kind: "the system audio", delay: { $0.delay }, what: "system audio delay", range: systemAudioDelays)
        }
        return Read(
            calibration: Calibration(cameras: cameras, microphones: microphones, systemAudio: systemAudio), notes: notes,
            unknownKeys: stored.unknownKeys)
    }

    public func jsonData() throws -> Data {
        try prettyJSON(self)
    }

    /// The picture delays a calibration run keeps, and the calibration file holds: a camera's frames wait at most
    /// `cameraDecisionDelay` for their tick.
    public static let pictureDelays = 0.0...0.4
    /// The audio input delays a calibration run keeps, and the calibration file holds, so none makes Stop wait long: a
    /// little below 0 is the speaker's reported delay being a little
    /// off; more means the reference is wrong.
    public static let audioInputDelays = -0.02...0.8
    /// The system audio delays a calibration run keeps: the system audio hears each calibration tone digitally, close to
    /// the screens' flash; it starts where the search for a calibration tone starts.
    public static let systemAudioDelays = -CalibrationAnalysis.earliest...0.2

    /// What `recording.json` says of a source with a delay applied or not.
    public static func manifestText(isFull: Bool) -> String { isFull ? "full" : "basic" }

    public func pictureDelay(uniqueID: String, format: CameraFormat) -> Double? {
        cameras.first { $0.uniqueID == uniqueID && $0.format == format.description }?.pictureDelay
    }

    public func audioInputDelay(uid: String) -> Double? {
        microphones.first { $0.uid == uid }?.audioInputDelay
    }

    /// How much earlier an audio source's sound is placed: an audio input's audio input delay, the system audio delay.
    public func delay(of id: AudioTracker.SourceID) -> Double? {
        switch id {
        case .input(let uid): audioInputDelay(uid: uid)
        case .systemAudio: systemAudio?.delay
        }
    }

    public func level(uniqueID: String, format: CameraFormat) -> Level {
        let measured = cameras.filter { $0.uniqueID == uniqueID }
        if let camera = measured.first(where: { $0.format == format.description }) {
            return .full(value: "picture delay \(Self.milliseconds(camera.pictureDelay)) ms", measured: camera.measured)
        }
        return measured.last.map { .setupChanged(format: $0.format) } ?? .basic
    }

    public func level(inputUID uid: String) -> Level {
        guard let microphone = microphones.first(where: { $0.uid == uid }) else { return .basic }
        return microphone.audioInputDelay.map { .full(value: "audio input delay \(Self.milliseconds($0)) ms", measured: microphone.measured) }
            ?? .heardNothing
    }

    public var systemAudioLevel: Level {
        systemAudio.map { .full(value: "system audio delay \(Self.milliseconds($0.delay)) ms", measured: $0.measured) } ?? .basic
    }

    private static func milliseconds(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }

    /// This calibration with a newer run's values replacing those of the same camera format or microphone; a newer
    /// microphone that is not measurable never replaces one with an audio input delay.
    public func merging(_ newer: Calibration) -> Calibration {
        let replacing = newer.microphones.filter { new in
            new.measurable || !microphones.contains { $0.uid == new.uid && $0.measurable }
        }
        return Calibration(
            cameras: cameras.filter { old in !newer.cameras.contains { $0.uniqueID == old.uniqueID && $0.format == old.format } }
                + newer.cameras,
            microphones: microphones.filter { old in !replacing.contains { $0.uid == old.uid } } + replacing,
            systemAudio: newer.systemAudio ?? systemAudio)
    }

    /// An empty object is no calibration yet.
    private struct Stored: Decodable {
        var cameras: LossyEntry<[LossyEntry<Camera>]>?
        var microphones: LossyEntry<[LossyEntry<Microphone>]>?
        var systemAudio: LossyEntry<SystemAudio>?
        var unknownKeys: [String] = []

        private enum CodingKeys: String, CodingKey { case cameras, microphones, systemAudio }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            cameras = try container.decodeIfPresent(LossyEntry<[LossyEntry<Camera>]>.self, forKey: .cameras)
            microphones = try container.decodeIfPresent(LossyEntry<[LossyEntry<Microphone>]>.self, forKey: .microphones)
            systemAudio = try container.decodeIfPresent(LossyEntry<SystemAudio>.self, forKey: .systemAudio)
            unknownKeys = try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue)
                .filter { CodingKeys(rawValue: $0) == nil }.sorted()
        }
    }
}
