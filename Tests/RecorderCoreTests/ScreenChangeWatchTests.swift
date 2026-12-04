import CoreGraphics
import Testing
@testable import RecorderCore

/// macOS holds the watch unretained, like IOKit the lid watch: let go without `cancel` (a recorder freed unstopped),
/// it must take its callback back, or the next screen change reaches freed memory.
@MainActor @Suite struct ScreenChangeWatchTests {
    final class Registrations {
        var registered: [UnsafeMutableRawPointer?] = []
        var removed: [UnsafeMutableRawPointer?] = []
    }

    private func watch(_ calls: Registrations, changed: @escaping @MainActor () -> Void = {}) -> ScreenChangeWatch {
        ScreenChangeWatch(changed: changed,
                          register: { _, info in calls.registered.append(info); return .success },
                          remove: { _, info in calls.removed.append(info) })
    }

    @Test func aWatchLetGoWithoutCancelTakesItsCallbackBack() {
        let calls = Registrations()
        var watch: ScreenChangeWatch? = watch(calls)
        #expect(watch != nil && calls.registered.count == 1)
        watch = nil
        #expect(calls.removed == calls.registered)
    }

    @Test func aCancelledWatchTakesItsCallbackBackOnce() {
        let calls = Registrations()
        let watch = watch(calls)
        watch.cancel()
        watch.cancel()
        #expect(calls.removed == calls.registered)
    }

    @Test func aScreenChangeIsPassedOnOnlyWhenItEnds() {
        let calls = Registrations()
        var changes = 0
        let watch = watch(calls) { changes += 1 }
        defer { watch.cancel() }
        ScreenChangeWatch.callback(1, .beginConfigurationFlag, calls.registered[0])
        #expect(changes == 0)
        ScreenChangeWatch.callback(1, .setModeFlag, calls.registered[0])
        #expect(changes == 1)
    }
}
