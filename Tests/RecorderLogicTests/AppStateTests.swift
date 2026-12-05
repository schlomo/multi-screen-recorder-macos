import Foundation
import Testing
@testable import RecorderLogic

@Suite struct AppStateTests {
    @Test func theLastOfferedCrashReportIsReadFromJSON() throws {
        let state = try AppState.read(json: Data(#"{"lastOfferedCrashReport": "msr-2026-11-14-212425.ips"}"#.utf8)).state
        #expect(state.lastOfferedCrashReport == "msr-2026-11-14-212425.ips")
    }

    @Test func anEmptyObjectMeansNothingOfferedYet() throws {
        #expect(try AppState.read(json: Data("{}".utf8)).state == .empty)
    }

    @Test func itRoundTrips() throws {
        let state = AppState(lastOfferedCrashReport: "msr-2026-11-14-212425.ips")
        #expect(try AppState.read(json: state.jsonData()).state == state)
        #expect(String(decoding: try state.jsonData(), as: UTF8.self)
            == #"{\#n  "lastOfferedCrashReport" : "msr-2026-11-14-212425.ips"\#n}\#n"#)
        #expect(try AppState.read(json: AppState.empty.jsonData()).state == .empty)
    }

    @Test func theStateFileIsWrittenLikeTheSettingsFile() throws {
        #expect(String(decoding: try AppState.empty.jsonData(), as: UTF8.self) == "{\n\n}\n")
    }

    @Test func aCrashReportIsOfferedOnceOnceItIsMarked() {
        let names = ["msr-2026-11-13-132800.ips", "msr-2026-11-14-212425.ips"]
        let installed = "/Applications/\(CrashReport.appBundleName)/Contents/MacOS/msr"
        let name = CrashReport.toOffer(fileNames: names, lastOffered: AppState.empty.lastOfferedCrashReport, procPath: { _ in installed })
        #expect(name == "msr-2026-11-14-212425.ips")
        let marked = AppState.empty.offering(name!)
        #expect(marked.lastOfferedCrashReport == name)
        #expect(CrashReport.toOffer(fileNames: names, lastOffered: marked.lastOfferedCrashReport, procPath: { _ in installed }) == nil)
    }

    @Test func contentThatIsNoStateObjectCannotBeRead() {
        #expect(throws: (any Error).self) { try AppState.read(json: Data("{".utf8)) }
        #expect(throws: (any Error).self) { try AppState.read(json: Data("[]".utf8)) }
    }

    /// A damaged entry is dropped and named; the other is kept (D95).
    @Test func aDamagedEntryIsDroppedAndTheOtherKept() throws {
        let crash = try AppState.read(json: Data(#"{"lastOfferedCrashReport": 3, "lastRecording": {"folder": "/r", "result": "ok", "noticeShown": true}}"#.utf8))
        #expect(crash.state.lastOfferedCrashReport == nil)
        #expect(crash.state.lastRecording == AppState.LastRecording(folder: "/r", result: .ok, noticeWanted: false, noticeShown: true))
        #expect(crash.notes == ["The app's memory of the last crash report offered could not be read and was dropped (it has the wrong type)."])
        let recording = try AppState.read(json: Data(#"{"lastOfferedCrashReport": "a.ips", "lastRecording": {"folder": "/r"}}"#.utf8))
        #expect(recording.state == AppState(lastOfferedCrashReport: "a.ips"))
        #expect(recording.notes == ["The app's memory of the last recording could not be read and was dropped (its result is missing)."])
    }

    @Test func anUnknownEntryIsReportedApartFromTheNotes() throws {
        let clean = try AppState.read(json: Data(#"{"future": 1}"#.utf8))
        #expect(clean.notes.isEmpty)
        #expect(clean.unknownKeys == ["future"])
        let damaged = try AppState.read(json: Data(#"{"future": 1, "lastRecording": 7}"#.utf8))
        #expect(damaged.notes == ["The app's memory of the last recording could not be read and was dropped (it is not an object)."])
    }

    /// A value this version does not know names its key.
    @Test func aValueNotKnownNamesItsKey() throws {
        let read = try AppState.read(json: Data(#"{"lastRecording": {"folder": "/r", "result": "bogus", "noticeShown": false}}"#.utf8))
        #expect(read.notes == ["The app's memory of the last recording could not be read and was dropped (its result is not a value this version knows)."])
    }

    @Test func theLastRecordingIsKeptInTheFile() throws {
        let state = AppState.empty.recorded(folder: "/Users/a/Movies/r", result: .problems, noticeWanted: true)
        #expect(state.lastRecording == AppState.LastRecording(
            folder: "/Users/a/Movies/r", result: .problems, noticeWanted: true, noticeShown: false))
        #expect(try AppState.read(json: state.jsonData()).state == state)
        // `result` stays beside `noticeWanted`, for a release before D84 that reads the file.
        #expect(String(decoding: try state.jsonData(), as: UTF8.self).contains(#""noticeWanted" : true"#))
        #expect(String(decoding: try state.jsonData(), as: UTF8.self).contains(#""result" : "problems""#))
        let shown = state.showingProblemsNotice()
        #expect(try AppState.read(json: shown.jsonData()).state == shown)
    }

    /// A state file the release before D84 wrote, with the recording's `result`, decodes: it wants no notice.
    @Test func aStateFileWithTheResultWantsNoNotice() throws {
        let state = try AppState.read(json: Data(#"{"lastRecording": {"folder": "/r", "result": "problems", "noticeShown": false}}"#.utf8)).state
        #expect(state.lastRecording == AppState.LastRecording(folder: "/r", result: .problems, noticeWanted: false))
        #expect(state.problemsNoticeFolder { _ in true } == nil)
    }

    @Test func theNoticeShowsOnceForARecordingThatWantsItWhoseFolderIsThere() {
        let wanted = AppState.empty.recorded(folder: "/r", result: .problems, noticeWanted: true)
        #expect(wanted.problemsNoticeFolder { _ in true } == "/r")
        #expect(wanted.problemsNoticeFolder { _ in false } == nil)
        #expect(wanted.showingProblemsNotice().problemsNoticeFolder { _ in true } == nil)
        #expect(AppState.empty.recorded(folder: "/r", result: .ok, noticeWanted: false).problemsNoticeFolder { _ in true } == nil)
        #expect(AppState.empty.problemsNoticeFolder { _ in true } == nil)
    }

    @Test func aNewRecordingReplacesTheLastOneAndItsNotice() {
        let shown = AppState.empty.recorded(folder: "/r1", result: .problems, noticeWanted: true).showingProblemsNotice()
        #expect(shown.recorded(folder: "/r2", result: .problems, noticeWanted: true).problemsNoticeFolder { _ in true } == "/r2")
        #expect(shown.recorded(folder: "/r2", result: .ok, noticeWanted: false).offering("c").lastRecording?.folder == "/r2")
    }
}
