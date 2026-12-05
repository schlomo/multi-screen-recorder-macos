import Foundation
import IOKit
import Synchronization
import Testing
@testable import RecorderCore

/// The lid is read from IOKit's `IOPMrootDomain`; the tests here hold for any Mac, with or without a lid.
@Suite struct LidTests {
    /// A Mac without a lid has no `AppleClamshellState` and reads as open; one with a lid reads its state.
    @Test func thisMacsLidIsRead() {
        let state = SystemLid.clamshellState()
        #expect(SystemLid().isClosed == (state ?? false))
    }

    /// Registers the listener; that a change calls it is seen only on a Mac whose lid is closed and opened.
    @MainActor @Test func aListenerForChangesOfThisMacsLidCanBeRegisteredAndCancelled() throws {
        let watch = try LidWatch { _ in }
        watch.cancel()
    }

    /// A watch let go without `cancel` (a recorder freed unstopped) must not leave IOKit calling into freed memory:
    /// the root domain's next message crashed the tests with signal 11 in `powerStateMessage` (2026-12-04).
    @MainActor @Test func aLidWatchLetGoWithoutCancelEndsItsNotification() throws {
        var watch: LidWatch? = try LidWatch(lid: StandInLid()) { _ in }
        let notification = try #require(watch?.notification)
        IOObjectRetain(notification)
        defer { IOObjectRelease(notification) }
        let held = IOObjectGetUserRetainCount(notification)
        watch = nil
        #expect(IOObjectGetUserRetainCount(notification) == held - 1)
    }

    final class StandInLid: LidSensor {
        private let closed = Mutex(false)
        var isClosed: Bool { get { closed.withLock { $0 } } set { closed.withLock { $0 = newValue } } }
    }

    /// IOKit sends every message of the root domain: only a change of the lid is passed on, with its new state.
    @MainActor @Test func onlyAChangeOfTheLidIsPassedOn() throws {
        let lid = StandInLid()
        var told: [Bool] = []
        let watch = try LidWatch(lid: lid) { told.append($0) }
        defer { watch.cancel() }
        watch.powerStateMessage()
        lid.isClosed = true
        watch.powerStateMessage()
        watch.powerStateMessage()
        lid.isClosed = false
        watch.powerStateMessage()
        #expect(told == [true, false])
    }
}
