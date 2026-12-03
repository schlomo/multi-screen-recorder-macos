import Testing
@testable import msr

/// `main` decides synchronously what runs, so the AppKit event loop of the
/// app and of `msr record` starts at the same synchronous point, never
/// inside a main-queue job, where it would never drain the main queue.
@Suite struct EntryRouteTests {
    @Test func noArgumentsIsTheApp() {
        guard case .app = EntryRoute(arguments: []) else { Issue.record("not the app"); return }
    }

    @Test func debugAloneIsTheAppWithDebug() {
        #expect(EntryRoute.asksForDebug(arguments: ["--debug"]))
        guard case .app = EntryRoute(arguments: ["--debug"]) else { Issue.record("not the app"); return }
    }

    @Test func recordIsParsedBeforeTheEventLoop() {
        guard case .record(let record) = EntryRoute(arguments: ["record", "--duration", "5", "--auto"]) else {
            Issue.record("not msr record")
            return
        }
        #expect(record.duration?.seconds == 300)
        #expect(record.flags.auto)
    }

    @Test func anyOtherCommandRunsWithoutTheEventLoop() {
        guard case .command(let command) = EntryRoute(arguments: ["version"]) else { Issue.record("not a command"); return }
        #expect(command is CommandLineInterface.Version)
    }

    @Test func aWrongArgumentIsAnErrorBeforeAnythingRuns() {
        guard case .failed = EntryRoute(arguments: ["record", "--bogus"]) else { Issue.record("not refused"); return }
    }

    @Test func quietIsAFlagOfRecord() {
        guard case .record(let record) = EntryRoute(arguments: ["record", "--quiet"]) else { Issue.record("not msr record"); return }
        #expect(record.quiet)
        #expect(!record.debug)
    }

    @Test func quietTogetherWithDebugIsAUsageError() {
        guard case .failed(let error) = EntryRoute(arguments: ["record", "--quiet", "--debug"]) else { Issue.record("not refused"); return }
        #expect(CommandLineInterface.message(for: error).contains("--quiet cannot be combined with --debug"))
    }

    @Test(arguments: ["version", "list", "check", "settings", "record", "calibrate"])
    func debugIsGivenBeforeOrAfterAnyCommand(command: String) {
        for arguments in [["--debug", command], [command, "--debug"]] {
            #expect(EntryRoute.asksForDebug(arguments: arguments), "\(arguments)")
            if case .failed(let error) = EntryRoute(arguments: arguments) {
                Issue.record("\(arguments) refused: \(CommandLineInterface.message(for: error))")
            }
        }
    }

    @Test func debugIsNotGivenWithoutIt() {
        #expect(!EntryRoute.asksForDebug(arguments: ["record", "--duration", "5"]))
        #expect(!EntryRoute.asksForDebug(arguments: ["settings", "--output-folder", "~/x"]))
    }

    @Test func debugBeforeRecordIsRecordsDebug() {
        guard case .record(let record) = EntryRoute(arguments: ["--debug", "record"]) else { Issue.record("not msr record"); return }
        #expect(record.debug)
    }

    @Test func debugBeforeRecordStillCannotBeQuiet() {
        guard case .failed(let error) = EntryRoute(arguments: ["--debug", "record", "--quiet"]) else { Issue.record("not refused"); return }
        #expect(CommandLineInterface.message(for: error).contains("--quiet cannot be combined with --debug"))
    }
}
