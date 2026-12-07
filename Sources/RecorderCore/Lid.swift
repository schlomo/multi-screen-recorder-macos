import Foundation
import IOKit
import RecorderLogic

/// Whether the laptop's lid is closed.
public protocol LidSensor: Sendable {
    var isClosed: Bool { get }
}

/// This Mac's lid, read from IOKit's `IOPMrootDomain` (`AppleClamshellState`); a Mac without a lid has no such
/// property and reads as open.
public struct SystemLid: LidSensor {
    public init() {}

    public var isClosed: Bool { Self.clamshellState() ?? false }

    /// The property's value: true when the lid is closed; nil on a Mac without a lid.
    static func clamshellState() -> Bool? {
        let rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard rootDomain != 0 else {
            RecorderLog.error("the power management root domain cannot be found, so the lid is read as open", category: "recorder")
            return nil
        }
        defer { IOObjectRelease(rootDomain) }
        return (IORegistryEntryCreateCFProperty(rootDomain, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? NSNumber)?.boolValue
    }
}

/// Follows the lid: `changed` is called on the main actor with whether the lid is now closed, when it closed or
/// opened, until `cancel` or until it is let go.
@MainActor
public final class LidWatch {
    private let changed: @MainActor (_ isClosed: Bool) -> Void
    private let lid: any LidSensor
    private var wasClosed: Bool
    private var port: IONotificationPortRef?
    private(set) var notification: io_object_t = 0

    public init(lid: any LidSensor = SystemLid(), changed: @escaping @MainActor (_ isClosed: Bool) -> Void) throws(DeviceReadError) {
        self.lid = lid
        self.changed = changed
        wasClosed = lid.isClosed
        let rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard rootDomain != 0 else { throw DeviceReadError("the power management root domain cannot be found, so the lid cannot be followed") }
        defer { IOObjectRelease(rootDomain) }
        let port = IONotificationPortCreate(kIOMainPortDefault)
        IONotificationPortSetDispatchQueue(port, .main)
        let status = IOServiceAddInterestNotification(
            port, rootDomain, kIOGeneralInterest,
            { refcon, _, _, _ in
                guard let refcon else { return }
                let watch = Unmanaged<LidWatch>.fromOpaque(refcon).takeUnretainedValue()
                MainActor.assumeIsolated { watch.powerStateMessage() }
            },
            Unmanaged.passUnretained(self).toOpaque(), &notification)
        guard status == KERN_SUCCESS else {
            IONotificationPortDestroy(port)
            throw DeviceReadError("the lid cannot be followed (IOKit error \(ErrorDetail.codeText(Int(status))))")
        }
        self.port = port
    }

    /// IOKit sends every message of the root domain: only a change of the lid is passed on.
    func powerStateMessage() {
        let isClosed = lid.isClosed
        guard isClosed != wasClosed else { return }
        wasClosed = isClosed
        changed(isClosed)
    }

    // IOKit holds the watch unretained: let go uncancelled, the root domain's next message would reach freed memory.
    isolated deinit { cancel() }

    public func cancel() {
        if notification != 0 { IOObjectRelease(notification) }
        notification = 0
        if let port { IONotificationPortDestroy(port) }
        port = nil
    }
}
