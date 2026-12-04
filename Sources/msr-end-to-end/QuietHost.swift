import ArgumentParser
import EndToEndLogic
import Foundation

/// Run on the host before the VM starts: waits for the host's 1-minute load to fall to `hostLoadLimit`, and when it
/// does not within `hostQuietWait`, says "not run: host busy" and exits 3, neither a pass nor a fail.
struct QuietHost: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "wait-for-quiet-host",
        abstract: "Waits for this Mac's load to fall low enough to start the VM; exits 3 when it does not.")

    static let busyExit: Int32 = 3

    func run() throws {
        let deadline = Date().addingTimeInterval(EndToEndValues.hostQuietWait)
        while true {
            var loads = [Double](repeating: 0, count: 3)
            guard getloadavg(&loads, 3) == 3 else { throw DriverError("getloadavg gave no load") }
            if !HostBusy.load(loads[0]) { return }
            guard Date() < deadline else {
                print(String(format: "msr-end-to-end: not run: host busy (1-minute load %.2f above %.1f for %.0f s)",
                             loads[0], EndToEndValues.hostLoadLimit, EndToEndValues.hostQuietWait))
                throw ExitCode(Self.busyExit)
            }
            Thread.sleep(forTimeInterval: EndToEndValues.hostLoadPoll)
        }
    }
}
