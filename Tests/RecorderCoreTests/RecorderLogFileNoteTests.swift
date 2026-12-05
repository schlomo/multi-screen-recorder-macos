import Foundation
import Synchronization
import Testing
@testable import RecorderCore

private final class NoteFile: RecordingLogFile {
    private let text = Mutex("")
    var appended: String { text.withLock { $0 } }
    func append(_ data: Data) throws { text.withLock { $0 += String(decoding: data, as: UTF8.self) } }
    func synchronize() throws {}
    func close() throws {}
}

extension GlobalRecordingLog {
    @Suite struct RecorderLogFileNoteTests {
        /// A file note goes to the running recording's recording log and nowhere else (standard error already told it).
        @Test func aFileNoteIsWrittenToTheRecordingLog() {
            let file = NoteFile()
            let log = RecordingLog(file: file, started: Date(), timeZone: .gmt, now: { 0 }, writing: { _ in })
            RecorderLog.recording(since: { 0 }, log: log)
            defer { RecorderLog.recording(since: nil, log: nil) }
            RecorderLog.fileNote("Calibration of Osmo dropped", category: "recorder")
            log.synchronize()
            #expect(file.appended.contains("Calibration of Osmo dropped"))
        }

        /// It touches the recording log and nothing else: without a running recording it writes nowhere.
        @Test func withoutARunningRecordingAFileNoteWritesNothing() {
            let file = NoteFile()
            let log = RecordingLog(file: file, started: Date(), timeZone: .gmt, now: { 0 }, writing: { _ in })
            RecorderLog.recording(since: nil, log: nil)
            RecorderLog.fileNote("Calibration of Osmo dropped", category: "recorder")
            log.synchronize()
            #expect(file.appended.isEmpty)
        }
    }
}
