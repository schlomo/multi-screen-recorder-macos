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
        /// Seconds its sound comes later than the host clock says.
        public var audioInputDelay: Double
        public var measured: String

        public init(uid: String, name: String, audioInputDelay: Double, measured: String) {
            self.uid = uid
            self.name = name
            self.audioInputDelay = audioInputDelay
            self.measured = measured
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

    /// A camera's calibration for the format it records in.
    public enum CameraState: Equatable, Sendable {
        case calibrated(Camera)
        /// Measured, but in another format: an earlier value of the camera.
        case setupChanged(Camera)
        case never
    }

    /// What the start window's button says about the cameras recorded: their worst state.
    public enum Urgency: Equatable, Sendable {
        case calibrated, recommended, needed

        /// Nil when no camera is recorded.
        public init?(of states: [CameraState]) {
            guard !states.isEmpty else { return nil }
            if states.contains(.never) {
                self = .needed
            } else if states.contains(where: { if case .setupChanged = $0 { true } else { false } }) {
                self = .recommended
            } else {
                self = .calibrated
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

    /// A value outside what a calibration run keeps, as from a hand-edited file.
    public struct OutOfRange: LocalizedError, Equatable, CustomStringConvertible {
        public var problem: String
        public var description: String { problem }
        public var errorDescription: String? { problem }
    }

    /// Every value must be one a calibration run keeps: a recording applies it as read.
    public init(json: Data) throws {
        let container = try JSONDecoder().decode(Stored.self, from: json)
        self.init(cameras: container.cameras ?? [], microphones: container.microphones ?? [], systemAudio: container.systemAudio)
        // The value as written, so one just outside a range never reads as inside it; calibrating needs a readable file.
        func check(_ name: String, _ what: String, _ value: Double, _ range: ClosedRange<Double>) throws(OutOfRange) {
            guard !range.contains(value) else { return }
            let bounds = "\(Int((range.lowerBound * 1000).rounded())) to \(Int((range.upperBound * 1000).rounded())) ms"
            throw OutOfRange(problem: "\(name): \(what) \(value) s, not \(bounds); delete the calibration file and calibrate again")
        }
        for camera in cameras { try check(camera.name, "picture delay", camera.pictureDelay, Self.pictureDelays) }
        for microphone in microphones { try check(microphone.name, "audio input delay", microphone.audioInputDelay, Self.audioInputDelays) }
        if let systemAudio { try check("System audio", "system audio delay", systemAudio.delay, Self.systemAudioDelays) }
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

    public func pictureDelay(uniqueID: String, format: CameraFormat) -> Double? {
        if case .calibrated(let camera) = state(uniqueID: uniqueID, format: format) { camera.pictureDelay } else { nil }
    }

    public func audioInputDelay(uid: String) -> Double? {
        microphones.first { $0.uid == uid }?.audioInputDelay
    }

    /// How much earlier an audio source's sound is placed: an audio input's audio input delay, the system audio delay.
    public func audioInputDelay(of id: AudioTracker.SourceID) -> Double? {
        switch id {
        case .input(let uid): audioInputDelay(uid: uid)
        case .systemAudio: systemAudio?.delay
        }
    }

    public func state(uniqueID: String, format: CameraFormat) -> CameraState {
        let measured = cameras.filter { $0.uniqueID == uniqueID }
        if let camera = measured.first(where: { $0.format == format.description }) { return .calibrated(camera) }
        return measured.last.map { .setupChanged($0) } ?? .never
    }

    /// This calibration with a newer run's values replacing those of the same camera format or microphone.
    public func merging(_ newer: Calibration) -> Calibration {
        Calibration(
            cameras: cameras.filter { old in !newer.cameras.contains { $0.uniqueID == old.uniqueID && $0.format == old.format } }
                + newer.cameras,
            microphones: microphones.filter { old in !newer.microphones.contains { $0.uid == old.uid } } + newer.microphones,
            systemAudio: newer.systemAudio ?? systemAudio)
    }

    /// An empty object is no calibration yet.
    private struct Stored: Decodable {
        var cameras: [Camera]?
        var microphones: [Microphone]?
        var systemAudio: SystemAudio?
    }
}
