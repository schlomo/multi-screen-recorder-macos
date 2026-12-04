import CoreGraphics
import RecorderLogic

/// Follows the screens: `changed` is called on the main actor after each screen change ends, until `cancel` or until
/// it is let go. macOS calls back on the main thread, under `NSApplication.run()`.
@MainActor
final class ScreenChangeWatch {
    typealias Register = (CGDisplayReconfigurationCallBack, UnsafeMutableRawPointer?) -> CGError
    typealias Remove = (CGDisplayReconfigurationCallBack, UnsafeMutableRawPointer?) -> Void

    private let changed: @MainActor () -> Void
    private let remove: Remove
    private var registered = false

    init(changed: @escaping @MainActor () -> Void, register: Register = CGDisplayRegisterReconfigurationCallback,
         remove: @escaping Remove = { _ = CGDisplayRemoveReconfigurationCallback($0, $1) }) throws(DeviceReadError) {
        self.changed = changed
        self.remove = remove
        let status = register(Self.callback, Unmanaged.passUnretained(self).toOpaque())
        guard status == .success else {
            throw DeviceReadError("the screen changes cannot be followed (CoreGraphics error \(ErrorDetail.codeText(Int(status.rawValue))))")
        }
        registered = true
    }

    // macOS holds the watch unretained: let go uncancelled, the next screen change would reach freed memory.
    isolated deinit { cancel() }

    func cancel() {
        guard registered else { return }
        registered = false
        remove(Self.callback, Unmanaged.passUnretained(self).toOpaque())
    }

    static let callback: CGDisplayReconfigurationCallBack = { _, flags, userInfo in
        guard let userInfo, !flags.contains(.beginConfigurationFlag) else { return }
        let watch = Unmanaged<ScreenChangeWatch>.fromOpaque(userInfo).takeUnretainedValue()
        MainActor.assumeIsolated { watch.changed() }
    }
}
