import Foundation

/// The system log a failed scenario saves (D66): what macOS logged
/// about video, media, screen capture and the display while it ran, for
/// a person to read when the recorder's own logs do not say why.
public enum SystemLog {
    /// Subsystems whose name contains one of these, any case.
    static let subsystems = ["videotoolbox", "coremedia", "avfoundation", "screencapturekit", "display", TestCameraProtocol.logSubsystem]
    /// Processes that log about the screens, their capture and the audio devices.
    static let processes = ["WindowServer", "replayd", "coreaudiod"]

    public static let fileName = "system.log"

    /// `log show`'s predicate.
    public static var predicate: String {
        (subsystems.map { "subsystem CONTAINS[c] \"\($0)\"" } + processes.map { "process == \"\($0)\"" }).joined(separator: " OR ")
    }

    /// `log show`'s start, in the local time and to the second, a second early so the start's own lines are in.
    public static func start(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date.addingTimeInterval(-1))
    }

    /// The text macOS logs when an audio device's I/O cycle came too late.
    public static let overloadText = "Audio IO Overload"

    /// How many audio overloads `log show`'s text holds.
    public static func overloads(in text: String) -> Int {
        text.split(separator: "\n").filter { $0.contains(overloadText) }.count
    }

    /// The arguments of `log` for the audio overloads since `date`.
    public static func overloadArguments(since date: Date, timeZone: TimeZone = .current) -> [String] {
        ["show", "--style", "compact", "--start", start(date, timeZone: timeZone), "--predicate", "eventMessage CONTAINS \"\(overloadText)\""]
    }

    /// The arguments of `log` for the lines since `date`.
    public static func arguments(since date: Date, timeZone: TimeZone = .current) -> [String] {
        ["show", "--style", "compact", "--start", start(date, timeZone: timeZone), "--predicate", predicate]
    }
}
