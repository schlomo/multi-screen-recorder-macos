import Foundation

/// What the test camera (`Sources/TestCamera`, a camera extension installed in the end-to-end VM) and the driver
/// share: its devices, its formats, its custom property and the protocol number that tells an old camera from the
/// checkout's (docs/design/vm-test-devices.md).
public enum TestCameraProtocol {
    /// Raised with every change of what the camera and the driver exchange; the driver stops on another.
    public static let version = 2
    /// The device model the camera reports: the protocol number is its last word.
    public static let model = "MSR Test Camera protocol \(version)"
    /// The subsystem the camera logs its errors under; `SystemLog` saves it.
    public static let logSubsystem = "org.schapiro.multiscreenrecorder.testcamera"
    public static let manufacturer = "MSR tests"
    public static let framesPerSecond: Int32 = 30

    public struct Device: Sendable, Equatable {
        public var name: String
        /// The device ID, which AVFoundation gives as the camera's unique ID.
        public var uniqueID: String
        /// Reports USB, so auto mode (All real) records it; otherwise virtual, left out under All real.
        public var isUSB: Bool
    }

    /// The camera the driver feeds: frames written into the feed's input stream go out of its output stream unchanged.
    public static let camera = Device(name: "MSR Test Camera", uniqueID: "6D535201-0000-4000-8000-000000000001", isUSB: true)
    /// Only its own moving pattern, there to prove the recorder leaves a virtual camera out under All real.
    public static let virtualCamera = Device(
        name: "MSR Test Camera Virtual", uniqueID: "6D535201-0000-4000-8000-000000000002", isUSB: false)

    /// The device the driver writes the camera's frames into: a device of its own, as Core Media I/O counts a device
    /// whose input stream runs as in use by another app, which the recorder treats differently (D76).
    public static let feed = Device(name: "MSR Test Camera Feed", uniqueID: "6D535201-0000-4000-8000-000000000003", isUSB: false)

    /// The formats every device offers, at 30 fps: landscape first.
    public static let landscape = ScreenSize(width: 1280, height: 720)
    public static let portrait = ScreenSize(width: 720, height: 1280)
    public static let formats = [landscape, portrait]

    /// The custom device property that makes the camera vanish and come back (`VanishRequest`): Core Media I/O's
    /// form for an extension's own property, its selector `vnsh`, a string.
    public static let vanishProperty = "4cc_vnsh_glob_0000"
    public static let vanishSelector: UInt32 = 0x766E_7368

    /// The protocol number a model string carries, nil for another camera's.
    public static func version(ofModel model: String) -> Int? {
        guard let match = model.wholeMatch(of: /MSR Test Camera protocol (\d+)/) else { return nil }
        return Int(match.1)
    }
}

/// How the camera is held: its picture is landscape or portrait, boxed between black bars in a frame of the other
/// orientation (D76).
public enum CameraHolding: String, Sendable, Equatable, CaseIterable {
    case landscape, portrait

    /// The format a camera held so opens in by itself.
    public var formatIndex: Int { self == .landscape ? 0 : 1 }
}

/// "Vanish for N ms, then come back held so": the camera removes its device and adds it again, with the active
/// format of that holding.
public struct VanishRequest: Sendable, Equatable {
    public var milliseconds: Int
    public var reappearsHeld: CameraHolding

    public init(milliseconds: Int, reappearsHeld: CameraHolding) {
        self.milliseconds = milliseconds
        self.reappearsHeld = reappearsHeld
    }

    /// "3000 portrait", as the property carries it.
    public var text: String { "\(milliseconds) \(reappearsHeld.rawValue)" }

    public init?(_ text: String) {
        guard let match = text.wholeMatch(of: /(\d{1,6}) (landscape|portrait)/), let milliseconds = Int(match.1),
              let holding = CameraHolding(rawValue: String(match.2)) else { return nil }
        self.init(milliseconds: milliseconds, reappearsHeld: holding)
    }
}
