import Foundation
import Testing

/// Runs a copy of scripts/test-with-snapshots beside a stand-in `test`, so the wrapper is tested without running the
/// whole suite.
@Suite struct TestWithSnapshotsScriptTests {
    /// Copies the script into a scratch folder with a stand-in `test` that records its arguments one per line, waits
    /// (at most 60 s) until the snapshots hold a process table and, with `helper`, a stack sample of a stand-in test
    /// process it starts, then exits with `status`. The stand-in test process is a shell script: a copy of a system program is killed by its
    /// code signature.
    private static func wrapped(exiting status: Int32, helper: Bool = false) throws -> ScratchFolder {
        let scratch = try ScratchFolder("TestWithSnapshotsScriptTests")
        let script = scratch.url.appending(path: "test-with-snapshots")
        try FileManager.default.copyItem(at: repositoryRoot.appending(path: "scripts/test-with-snapshots"), to: script)
        let standIn = scratch.url.appending(path: "test")
        try """
            #!/bin/sh
            dir=$(dirname "$0")
            printf '%s\\n' "$@" > "$dir/arguments"
            \(helper ? "printf '#!/bin/sh\\nwhile :; do sleep 1; done\\n' > \"$dir/swiftpm-testing-helper\"; chmod +x \"$dir/swiftpm-testing-helper\"; \"$dir/swiftpm-testing-helper\" & helper=$!" : "")
            tries=0
            until grep -q PID "$dir/snapshots/snapshots.txt" 2>/dev/null \
                \(helper ? "&& ls \"$dir\"/snapshots/sample-* >/dev/null 2>&1" : ""); do
                tries=$((tries + 1))
                [ "$tries" -gt 600 ] && break
                sleep 0.1
            done
            \(helper ? "kill \"$helper\"" : "")
            exit \(status)

            """.write(to: standIn, atomically: true, encoding: .utf8)
        for file in [script, standIn] {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path(percentEncoded: false))
        }
        return scratch
    }

    @Test(arguments: [0, 7] as [Int32])
    func exitsAsTheTestsDoAndKeepsASnapshot(status: Int32) async throws {
        let scratch = try Self.wrapped(exiting: status)
        defer { scratch.remove() }
        let snapshots = scratch.url.appending(path: "snapshots")
        let outcome = try await run(scratch.url.appending(path: "test-with-snapshots"),
                                    [snapshots.path(percentEncoded: false), "--filter", "Some Tests"])
        #expect(outcome.status == status, "\(outcome.errors)")
        #expect(try String(contentsOf: scratch.url.appending(path: "arguments"), encoding: .utf8) == "--filter\nSome Tests\n")
        let written = try String(contentsOf: snapshots.appending(path: "snapshots.txt"), encoding: .utf8)
        #expect(written.hasPrefix("=== "), "\(written)")
        #expect(written.contains("PID"), "the process table: \(written)")
        #expect(!written.contains("failed"), "\(written)")
    }

    /// From `SAMPLES_FROM` on, each test process gets a stack sample.
    @Test func samplesTheTestProcesses() async throws {
        let scratch = try Self.wrapped(exiting: 0, helper: true)
        defer { scratch.remove() }
        let snapshots = scratch.url.appending(path: "snapshots")
        let outcome = try await run(scratch.url.appending(path: "test-with-snapshots"), [snapshots.path(percentEncoded: false)],
                                    environment: ["SNAPSHOT_EVERY": "1", "SAMPLES_FROM": "0", "SAMPLE_EVERY": "1"])
        #expect(outcome.status == 0, "\(outcome.errors)")
        let samples = try FileManager.default.contentsOfDirectory(atPath: snapshots.path(percentEncoded: false))
            .filter { $0.hasPrefix("sample-") }
        #expect(!samples.isEmpty, "no sample-<seconds>-<pid>.txt")
    }

    @Test func endsItsWatcherWithTheTests() async throws {
        let scratch = try Self.wrapped(exiting: 0)
        defer { scratch.remove() }
        let snapshots = scratch.url.appending(path: "snapshots")
        _ = try await run(scratch.url.appending(path: "test-with-snapshots"), [snapshots.path(percentEncoded: false)])
        let pgrep = try await run(URL(filePath: "/usr/bin/env"), ["pgrep", "-f", scratch.url.path(percentEncoded: false)])
        #expect(pgrep.output.isEmpty, "a process of the scratch folder still runs: \(pgrep.output)")
    }

    @Test func needsAFolder() async throws {
        let outcome = try await run(repositoryRoot.appending(path: "scripts/test-with-snapshots"))
        #expect(outcome.status != 0)
        #expect(outcome.errors.contains("needs a folder"), "\(outcome.errors)")
    }
}
