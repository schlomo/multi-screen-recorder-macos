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
    }

    @Test(arguments: ["version", "list", "check", "settings", "record", "calibrate"])
    func debugIsGivenBeforeAnyCommand(command: String) {
        #expect(EntryRoute.asksForDebug(arguments: ["--debug", command]))
        if case .failed(let error) = EntryRoute(arguments: ["--debug", command]) {
            Issue.record("--debug \(command) refused: \(CommandLineInterface.message(for: error))")
        }
    }

    /// `--debug` is global, like `--version`: after a command it is a usage error that says where it goes.
    @Test(arguments: ["version", "list", "check", "settings", "record", "calibrate"])
    func debugAfterACommandIsAUsageError(command: String) {
        #expect(!EntryRoute.asksForDebug(arguments: [command, "--debug"]))
        guard case .failed(let error) = EntryRoute(arguments: [command, "--debug"]) else { Issue.record("\(command) --debug not refused"); return }
        #expect(CommandLineInterface.message(for: error) == "--debug goes before the command: msr --debug \(command)")
    }

    /// The hint names the command, not a second `--debug`.
    @Test func aRepeatedDebugHintsTheCommand() {
        guard case .failed(let error) = EntryRoute(arguments: ["--debug", "--debug", "version"]) else { Issue.record("not refused"); return }
        #expect(CommandLineInterface.message(for: error) == "--debug goes before the command: msr --debug version")
    }

    @Test func versionIsAGlobalOption() {
        guard case .failed(let error) = EntryRoute(arguments: ["--version"]) else { Issue.record("--version not the parser's exit"); return }
        #expect(CommandLineInterface.exitCode(for: error) == .success)
    }

    @Test func debugIsNotGivenWithoutIt() {
        #expect(!EntryRoute.asksForDebug(arguments: ["record", "--duration", "5"]))
        #expect(!EntryRoute.asksForDebug(arguments: ["settings", "--output-folder", "~/x"]))
    }

    @Test func debugBeforeRecordIsStillRecord() {
        guard case .record(let record) = EntryRoute(arguments: ["--debug", "record", "--duration", "5"]) else { Issue.record("not msr record"); return }
        #expect(record.duration?.seconds == 300)
    }

    @Test func debugBeforeRecordCannotBeQuiet() {
        guard case .failed(let error) = EntryRoute(arguments: ["--debug", "record", "--quiet"]) else { Issue.record("not refused"); return }
        #expect(CommandLineInterface.message(for: error).contains("--quiet cannot be combined with --debug"))
    }
}
