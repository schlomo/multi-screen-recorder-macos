import Foundation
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
        let watch = try LidWatch {}
        watch.cancel()
    }
}
