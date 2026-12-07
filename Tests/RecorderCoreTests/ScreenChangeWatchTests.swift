import CoreGraphics
import RecorderLogic
import Testing
@testable import RecorderCore

/// macOS holds the watch unretained, like IOKit the lid watch: let go without `cancel` (a recorder freed unstopped),
/// it must take its callback back, or the next screen change reaches freed memory.
@MainActor @Suite struct ScreenChangeWatchTests {
    final class Registrations {
        var registered: [UnsafeMutableRawPointer?] = []
        var removed: [UnsafeMutableRawPointer?] = []
    }

    private func watch(_ calls: Registrations, changed: @escaping @MainActor () -> Void = {}) throws -> ScreenChangeWatch {
        try ScreenChangeWatch(changed: changed,
                          register: { _, info in calls.registered.append(info); return .success },
                          remove: { _, info in calls.removed.append(info) })
    }

    @Test func aFailedRegistrationIsAnErrorTheCallerSees() {
        let calls = Registrations()
        let error = #expect(throws: DeviceReadError.self) {
            _ = try ScreenChangeWatch(changed: {}, register: { _, _ in .failure }, remove: { _, info in calls.removed.append(info) })
        }
        #expect(error?.description.hasPrefix("the screen changes cannot be followed") == true, "\(String(describing: error))")
        #expect(calls.removed.isEmpty)
    }

    @Test func aWatchLetGoWithoutCancelTakesItsCallbackBack() throws {
        let calls = Registrations()
        var watch: ScreenChangeWatch? = try watch(calls)
        #expect(watch != nil && calls.registered.count == 1)
        watch = nil
        #expect(calls.removed == calls.registered)
    }

    @Test func aCancelledWatchTakesItsCallbackBackOnce() throws {
        let calls = Registrations()
        let watch = try watch(calls)
        watch.cancel()
        watch.cancel()
        #expect(calls.removed == calls.registered)
    }

    @Test func aScreenChangeIsPassedOnOnlyWhenItEnds() throws {
        let calls = Registrations()
        var changes = 0
        let watch = try watch(calls) { changes += 1 }
        defer { watch.cancel() }
        ScreenChangeWatch.callback(1, .beginConfigurationFlag, calls.registered[0])
        #expect(changes == 0)
        ScreenChangeWatch.callback(1, .setModeFlag, calls.registered[0])
        #expect(changes == 1)
    }
}
