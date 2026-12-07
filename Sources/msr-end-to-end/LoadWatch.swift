import EndToEndLogic
import Foundation

/// Snapshots of `ps` every `interval` while a calibration run records, and the audio overloads macOS logged: what took
/// the VM's CPU, for the run log (`ProcessLoad`).
final class LoadWatch: @unchecked Sendable {
    static let interval = 2.0
    private let ps: String, log: String
    private let lock = NSLock()
    private var first: ProcessLoad.Snapshot = [:], last: ProcessLoad.Snapshot = [:]
    private var running = true
    private let started = Date()
    private let stopped = DispatchSemaphore(value: 0)

    init() throws {
        ps = try Media.onPath("ps")
        log = try Media.onPath("log")
        let thread = Thread { [self] in
            while lock.withLock({ running }) {
                if let text = try? Self.output(ps, ProcessLoad.psArguments) {
                    let snapshot = ProcessLoad.parse(text)
                    lock.withLock {
                        first.merge(snapshot) { kept, _ in kept }
                        last.merge(snapshot) { _, new in new }
                    }
                }
                Thread.sleep(forTimeInterval: Self.interval)
            }
            stopped.signal()
        }
        thread.qualityOfService = .utility
        thread.start()
    }

    /// Stops the snapshots; the run log's line: the overloads and the busiest processes since the start.
    func stop() -> String {
        lock.withLock { running = false }
        stopped.wait()
        let overloads = (try? Self.output(log, SystemLog.overloadArguments(since: started))).map(SystemLog.overloads) .map(String.init) ?? "unknown"
        return lock.withLock {
            "\(overloads) audio overloads; " + ProcessLoad.busiest(first: first, last: last, wall: Date().timeIntervalSince(started), top: 6)
        }
    }

    private static func output(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
