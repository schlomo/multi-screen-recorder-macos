import Foundation

/// Which audio inputs are recorded, as the steps of the window's slider.
public enum AudioMode: String, CaseIterable, Sendable, Encodable {
    case none
    case defaultMicrophone = "default-microphone"
    case wired
    case allInputs = "all-inputs"

    /// The word on the slider.
    public var shownName: String {
        switch self {
        case .none: "None"
        case .defaultMicrophone: "Default microphone"
        case .wired: "Wired"
        case .allInputs: "All"
        }
    }

    /// Said under the slider.
    public static let bluetoothAndVirtualNote =
        "Bluetooth and virtual microphones are recorded only under All, or when they are the default microphone:"
        + " recording a Bluetooth headset's microphone switches it to call quality, and a virtual microphone"
        + " often carries a copy of other sound."

    /// The position of this audio mode on the slider, which runs over `allCases`.
    public var sliderIndex: Double { indexOnSlider(of: self, in: Self.allCases) }

    /// The audio mode the slider's `position` selects (rounded, kept in range),
    /// or nil when that is this one: nothing to change, save or check.
    public func choosing(sliderPosition position: Double) -> AudioMode? {
        sliderChoice(at: position, in: Self.allCases, current: self)
    }
}

/// Which cameras are recorded, as the steps of the window's slider (D74).
public enum CameraMode: String, CaseIterable, Sendable, Encodable {
    case none
    case defaultCamera = "default-camera"
    case real
    case allCameras = "all-cameras"

    /// The word on the slider.
    public var shownName: String {
        switch self {
        case .none: "None"
        case .defaultCamera: "Default camera"
        case .real: "All real"
        case .allCameras: "All"
        }
    }

    /// Said under the slider.
    public static let leftOutNote = "Virtual cameras and iPhone cameras (Continuity Camera, Desk View) are recorded only under All:"
        + " a virtual camera often carries a copy of a screen or of another camera."

    /// The position of this camera mode on the slider, which runs over `allCases`.
    public var sliderIndex: Double { indexOnSlider(of: self, in: Self.allCases) }

    /// The camera mode the slider's `position` selects (rounded, kept in range),
    /// or nil when that is this one: nothing to change, save or check.
    public func choosing(sliderPosition position: Double) -> CameraMode? {
        sliderChoice(at: position, in: Self.allCases, current: self)
    }
}

/// A key of the settings file that has a flag with a value, of the same name
/// in kebab case. `auto` is the plain flag `--auto`, see `Settings.autoKey`.
public enum SettingKey: String, CaseIterable, Sendable {
    case resolution
    case audioMode
    case cameraMode
    case systemAudio
    case limitCameras
    case outputFolder
    case requiredRecordingHours
    case lowDiskWarningMinutes

    public var flagName: String {
        "--" + rawValue.replacing(/[A-Z]/) { "-" + $0.output.lowercased() }
    }
}

public struct Settings: Equatable, Sendable, Encodable {
    /// Auto mode: every screen at Native, the audio mode Wired and the
    /// camera mode All real, whatever `resolution`, `audioMode` and `cameraMode` say.
    public var auto: Bool
    public var resolution: RecordingResolution
    public var audioMode: AudioMode
    public var cameraMode: CameraMode
    public var systemAudio: Bool
    /// Cameras at most 1080p: a camera's box is the recording resolution's
    /// limited to `RecorderValues.cameraLargestSize` (D74). Not set by auto mode.
    public var limitCameras: Bool
    /// As written in the settings file, possibly starting with `~`.
    public var outputFolder: String
    public var requiredRecordingHours: Double
    public var lowDiskWarningMinutes: Double

    public init(
        auto: Bool,
        resolution: RecordingResolution,
        audioMode: AudioMode,
        cameraMode: CameraMode,
        systemAudio: Bool,
        limitCameras: Bool = true,
        outputFolder: String,
        requiredRecordingHours: Double,
        lowDiskWarningMinutes: Double
    ) {
        self.auto = auto
        self.resolution = resolution
        self.audioMode = audioMode
        self.cameraMode = cameraMode
        self.systemAudio = systemAudio
        self.limitCameras = limitCameras
        self.outputFolder = outputFolder
        self.requiredRecordingHours = requiredRecordingHours
        self.lowDiskWarningMinutes = lowDiskWarningMinutes
    }

    /// The settings file's key of `auto`, which has no value flag.
    public static let autoKey = "auto"

    /// What auto mode chooses; also the defaults of the three sliders, so
    /// turning auto mode off changes nothing until a slider is moved.
    public static let autoResolution = RecordingResolution.native
    public static let autoAudioMode = AudioMode.wired
    public static let autoCameraMode = CameraMode.real

    public static let defaults = Settings(
        auto: true,
        resolution: autoResolution,
        audioMode: autoAudioMode,
        cameraMode: autoCameraMode,
        systemAudio: true,
        limitCameras: true,
        outputFolder: "~/Movies/Multi Screen Recorder",
        requiredRecordingHours: 2,
        lowDiskWarningMinutes: 20
    )

    /// The resolution a recording with these settings uses.
    public var effectiveResolution: RecordingResolution { auto ? Self.autoResolution : resolution }

    /// The audio mode a recording with these settings uses.
    public var effectiveAudioMode: AudioMode { auto ? Self.autoAudioMode : audioMode }

    /// The camera mode a recording with these settings uses.
    public var effectiveCameraMode: CameraMode { auto ? Self.autoCameraMode : cameraMode }

    /// Whether the camera mode includes the camera, the one rule for which
    /// cameras a recording records: a virtual camera only under All (D74).
    public func cameraModeIncludes(_ camera: CameraInfo) -> Bool {
        switch effectiveCameraMode {
        case .none: false
        case .defaultCamera: camera.isDefault && !camera.isVirtual && !camera.isContinuity
        case .real: !camera.isVirtual && !camera.isContinuity
        case .allCameras: true
        }
    }

    /// Whether the audio mode includes the audio input: the settings' part
    /// of `AudioTracker.records`, the one rule for what a recording records.
    /// The default microphone is included in every audio mode but none,
    /// whatever its transport.
    public func audioModeIncludes(_ input: AudioInputInfo) -> Bool {
        switch effectiveAudioMode {
        case .none: false
        case .defaultMicrophone: input.isDefault
        case .wired: input.isDefault || input.transport.isWired
        case .allInputs: true
        }
    }

    /// Why the audio input is not recorded, as the table of what will be recorded says it after its
    /// name: nil when it is recorded, and under the audio modes None and Default microphone, whose
    /// settings line gives the reason. Under Wired it is the input's connection; with any mode that
    /// includes it, it is a closed lid (a built-in input) or a missing Core Audio ID.
    public func reasonNotRecorded(_ input: AudioInputInfo) -> String? {
        guard !AudioTracker.records(input, settings: self) else { return nil }
        if audioModeIncludes(input) { return input.isLidClosed ? "lid closed" : "no device ID" }
        return effectiveAudioMode == .wired ? input.transport.notWiredReason : nil
    }

    public func outputFolderURL(homeFolder: URL) -> URL {
        if outputFolder == "~" { return homeFolder }
        if outputFolder.hasPrefix("~/") {
            return homeFolder.appending(path: String(outputFolder.dropFirst(2)), directoryHint: .isDirectory)
        }
        return URL(filePath: outputFolder, directoryHint: .isDirectory)
    }

    /// How a chosen folder is written into the settings: inside the home
    /// folder with `~`, elsewhere as an absolute path.
    public static func outputFolderSetting(for folder: URL, homeFolder: URL) -> String {
        let path = folder.standardizedFileURL.path(percentEncoded: false).trimmingSuffix("/")
        let home = homeFolder.standardizedFileURL.path(percentEncoded: false).trimmingSuffix("/")
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }
}

extension String {
    fileprivate func trimmingSuffix(_ suffix: String) -> String {
        count > suffix.count && hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}

// MARK: - Errors

/// A flag the person gave that cannot be used; a usage error.
public enum SettingsError: Error, Equatable, Sendable, CustomStringConvertible {
    case invalidFlagValue(flag: String, value: String, expected: String)
    case conflictingFlags(flag: String)

    public var description: String {
        switch self {
        case .invalidFlagValue(let flag, let value, let expected):
            "invalid value \"\(value)\" for \(flag), expected \(expected)"
        case .conflictingFlags(let flag): "--auto cannot be combined with \(flag)"
        }
    }
}

// MARK: - Values

private enum Expected {
    static func oneOf(_ words: [String]) -> String { "one of " + words.joined(separator: ", ") }
    static let resolution = oneOf(RecordingResolution.allCases.map(\.rawValue))
    static let audioMode = oneOf(AudioMode.allCases.map(\.rawValue))
    static let cameraMode = oneOf(CameraMode.allCases.map(\.rawValue))
    static let jsonSwitch = "true or false"
    static let flagSwitch = "on or off"
    static let folder = "a folder path starting with / or ~"
    static let positiveNumber = "a number greater than 0"
}

private func validFolder(_ path: String) -> String? {
    path == "~" || path.hasPrefix("~/") || path.hasPrefix("/") ? path : nil
}

private func validPositive(_ number: Double) -> Double? {
    number.isFinite && number > 0 ? number : nil
}

/// A value as it appears in JSON, so a wrong type is reported against its key.
private enum JSONValue: Decodable {
    case bool(Bool)
    case number(Double)
    case string(String)
    case other

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else {
            self = .other
        }
    }
}

/// A key of the settings file that was not used, and why.
public struct IgnoredSetting: Equatable, Sendable {
    /// What the whole file is called when none of it can be used.
    static let wholeFile = "the whole file"

    public var key: String
    public var reason: String

    public init(key: String, reason: String) {
        self.key = key
        self.reason = reason
    }
}

/// What a settings file gave: the settings, with the default for every key
/// that is missing or was ignored, and what was ignored.
public struct SettingsRead: Equatable, Sendable {
    public var settings: Settings
    public var ignored: [IgnoredSetting]
    /// The file on disk still holds what could not be read: it could not be set aside, so it must not be overwritten.
    public var damagedOriginalRemains: Bool

    public init(settings: Settings, ignored: [IgnoredSetting], damagedOriginalRemains: Bool = false) {
        self.settings = settings
        self.ignored = ignored
        self.damagedOriginalRemains = damagedOriginalRemains
    }

    /// The line for standard error, nil when nothing was ignored.
    public var note: String? {
        guard !ignored.isEmpty else { return nil }
        let named = ignored.map { "\($0.key) (\($0.reason))" }.joined(separator: ", ")
        return "Settings file: ignored \(named); using defaults for those."
    }

    /// The sentence for the start window's alert, nil unless the whole file was set aside: a key not understood is
    /// only named on standard error (D44).
    public var setAsideNote: String? {
        guard let whole = ignored.first(where: { $0.key == IgnoredSetting.wholeFile }) else { return nil }
        return "The settings file could not be used (\(whole.reason)); the defaults are used."
    }
}

extension Settings {
    /// Reads a settings file's content, never refusing it: a missing key
    /// keeps its default, an unknown key or an invalid value is ignored and
    /// reported, and content that is no JSON object gives the defaults.
    public static func read(json data: Data) -> SettingsRead {
        let object: [String: JSONValue]
        do {
            object = try JSONDecoder().decode([String: JSONValue].self, from: data)
        } catch {
            let isFragment = (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
            return SettingsRead(
                settings: .defaults,
                ignored: [IgnoredSetting(key: IgnoredSetting.wholeFile,
                                         reason: isFragment ? "not a JSON object" : "not valid JSON")])
        }
        var settings = Settings.defaults
        var ignored: [IgnoredSetting] = []
        for (name, value) in object.sorted(by: { $0.key < $1.key }) {
            if name == autoKey {
                if case .bool(let flag) = value {
                    settings.auto = flag
                } else {
                    ignored.append(IgnoredSetting(key: name, reason: "invalid value, expected \(Expected.jsonSwitch)"))
                }
                continue
            }
            guard let key = SettingKey(rawValue: name) else {
                ignored.append(IgnoredSetting(key: name, reason: "unknown key"))
                continue
            }
            if let expected = settings.set(key, fromJSON: value) {
                ignored.append(IgnoredSetting(key: name, reason: "invalid value, expected \(expected)"))
            }
        }
        return SettingsRead(settings: settings, ignored: ignored)
    }

    /// Sets the key from its JSON value; what is expected instead when the value is invalid.
    private mutating func set(_ key: SettingKey, fromJSON value: JSONValue) -> String? {
        switch (key, value) {
        case (.resolution, .string(let text)):
            guard let parsed = RecordingResolution(rawValue: text) else { return Expected.resolution }
            resolution = parsed
        case (.resolution, _): return Expected.resolution
        case (.audioMode, .string(let text)):
            guard let parsed = AudioMode(rawValue: text) else { return Expected.audioMode }
            audioMode = parsed
        case (.audioMode, _): return Expected.audioMode
        case (.cameraMode, .string(let text)):
            guard let parsed = CameraMode(rawValue: text) else { return Expected.cameraMode }
            cameraMode = parsed
        case (.cameraMode, _): return Expected.cameraMode
        case (.systemAudio, .bool(let flag)): systemAudio = flag
        case (.systemAudio, _): return Expected.jsonSwitch
        case (.limitCameras, .bool(let flag)): limitCameras = flag
        case (.limitCameras, _): return Expected.jsonSwitch
        case (.outputFolder, .string(let text)):
            guard let parsed = validFolder(text) else { return Expected.folder }
            outputFolder = parsed
        case (.outputFolder, _): return Expected.folder
        case (.requiredRecordingHours, .number(let number)):
            guard let parsed = validPositive(number) else { return Expected.positiveNumber }
            requiredRecordingHours = parsed
        case (.requiredRecordingHours, _): return Expected.positiveNumber
        case (.lowDiskWarningMinutes, .number(let number)):
            guard let parsed = validPositive(number) else { return Expected.positiveNumber }
            lowDiskWarningMinutes = parsed
        case (.lowDiskWarningMinutes, _): return Expected.positiveNumber
        }
        return nil
    }

    /// The settings file's content, whole, in its current form.
    public func jsonData() throws -> Data {
        try prettyJSON(self)
    }

    /// The settings with command-line flag values applied, keyed by setting.
    /// A choice flag (`--resolution`, `--audio-mode`, `--camera-mode`) turns auto mode off for the run; `--auto` turns it on
    /// and cannot be combined with a choice flag.
    public func applying(flags: [SettingKey: String], auto forceAuto: Bool = false) throws(SettingsError) -> Settings {
        if forceAuto, let choice = [SettingKey.resolution, .audioMode, .cameraMode].first(where: { flags[$0] != nil }) {
            throw .conflictingFlags(flag: choice.flagName)
        }
        var settings = self
        if forceAuto { settings.auto = true }
        for key in SettingKey.allCases {
            guard let text = flags[key] else { continue }
            func invalid(_ expected: String) -> SettingsError {
                .invalidFlagValue(flag: key.flagName, value: text, expected: expected)
            }
            switch key {
            case .resolution:
                guard let parsed = RecordingResolution(rawValue: text) else { throw invalid(Expected.resolution) }
                settings.resolution = parsed
                settings.auto = false
            case .audioMode:
                guard let parsed = AudioMode(rawValue: text) else { throw invalid(Expected.audioMode) }
                settings.audioMode = parsed
                settings.auto = false
            case .cameraMode:
                guard let parsed = CameraMode(rawValue: text) else { throw invalid(Expected.cameraMode) }
                settings.cameraMode = parsed
                settings.auto = false
            case .systemAudio:
                switch text {
                case "on": settings.systemAudio = true
                case "off": settings.systemAudio = false
                default: throw invalid(Expected.flagSwitch)
                }
            case .limitCameras:
                switch text {
                case "on": settings.limitCameras = true
                case "off": settings.limitCameras = false
                default: throw invalid(Expected.flagSwitch)
                }
            case .outputFolder:
                guard let parsed = validFolder(text) else { throw invalid(Expected.folder) }
                settings.outputFolder = parsed
            case .requiredRecordingHours:
                guard let parsed = Double(text).flatMap(validPositive) else { throw invalid(Expected.positiveNumber) }
                settings.requiredRecordingHours = parsed
            case .lowDiskWarningMinutes:
                guard let parsed = Double(text).flatMap(validPositive) else { throw invalid(Expected.positiveNumber) }
                settings.lowDiskWarningMinutes = parsed
            }
        }
        return settings
    }
}

// MARK: - The file

public struct SettingsFileError: Error, Sendable, CustomStringConvertible {
    public let fileURL: URL
    public let reason: String

    public var description: String { "Settings file \(fileURL.path(percentEncoded: false)) cannot be written (\(reason))" }
}

/// The settings file: never refused, written only when a person saves; one
/// that cannot be read at all is set aside first (D95).
public struct SettingsFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static func standard(homeFolder: URL) -> SettingsFile {
        SettingsFile(url: homeFolder.appending(
            path: "Library/Application Support/Multi Screen Recorder/settings.json"))
    }

    /// What the file gives; the defaults for a missing file, which is not
    /// written, and for one that cannot be read or is no JSON object, which
    /// is set aside first (D95).
    public func load() -> SettingsRead {
        let data: Data
        do {
            guard let contents = try SetAsideFile.contents(of: url) else { return SettingsRead(settings: .defaults, ignored: []) }
            data = contents
        } catch {
            let said = SetAsideFile.saying(url)
            return SettingsRead(
                settings: .defaults,
                ignored: [IgnoredSetting(key: IgnoredSetting.wholeFile, reason: "cannot be read: \(ErrorDetail(error).text), \(said.sentence)")],
                damagedOriginalRemains: !said.succeeded)
        }
        var read = Settings.read(json: data)
        // The next save must not overwrite what cannot be read at all (D95).
        if let whole = read.ignored.firstIndex(where: { $0.key == IgnoredSetting.wholeFile }) {
            let said = SetAsideFile.saying(url)
            read.ignored[whole].reason += ", \(said.sentence)"
            read.damagedOriginalRemains = !said.succeeded
        }
        return read
    }

    /// Whether the file on disk is one that cannot be read at all, which only a set-aside removes (D95).
    private var holdsAFileThatCannotBeRead: Bool {
        do {
            guard let data = try SetAsideFile.contents(of: url) else { return false }
            return Settings.read(json: data).ignored.contains { $0.key == IgnoredSetting.wholeFile }
        } catch {
            return true
        }
    }

    public func save(_ settings: Settings) throws(SettingsFileError) {
        guard !holdsAFileThatCannotBeRead else {
            throw SettingsFileError(fileURL: url, reason: "the file as it is could not be set aside, so it is not overwritten")
        }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try settings.jsonData().write(to: url, options: .atomic)
        } catch {
            throw SettingsFileError(fileURL: url, reason: ErrorDetail(error).text)
        }
    }
}
