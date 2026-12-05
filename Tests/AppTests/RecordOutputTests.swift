import Foundation
import RecorderCore
import RecorderLogic
import Synchronization
import Testing
@testable import msr

/// Where each kind of text of `msr record` goes, with and without `--quiet`, and when the status line is drawn.
@Suite struct RecordOutputTests {
    private final class Collected: Sendable {
        private let lines = Mutex<[String]>([])
        func add(_ text: String) { lines.withLock { $0.append(text) } }
        var all: [String] { lines.withLock { $0 } }
    }

    private func output(quiet: Bool, isTerminal: Bool = true) -> (RecordOutput, standardOutput: Collected, standardError: Collected) {
        let out = Collected()
        let err = Collected()
        let writer = StandardErrorWriter(isTerminal: isTerminal, width: { 80 }, sink: { err.add($0) })
        return (RecordOutput(quiet: quiet, standardOutput: { out.add($0) }, standardError: writer), out, err)
    }

    private func destination(_ kind: RecordOutput.Kind, quiet: Bool) -> RecordOutput.Destination {
        RecordOutput(quiet: quiet, standardOutput: { _ in }, standardError: .shared).destination(of: kind)
    }

    @Test func theFolderPathIsTheOnlyStandardOutputAndAlwaysThere() {
        for kind in RecordOutput.Kind.allCases {
            for quiet in [false, true] {
                #expect((destination(kind, quiet: quiet) == .standardOutput) == (kind == .recordingFolder), "\(kind) quiet \(quiet)")
            }
        }
    }

    @Test(arguments: [RecordOutput.Kind.banner, .whatWillBeRecorded, .readyCheckPassed, .recordingFolderNotice,
                      .stopMessage, .event, .failureEvent, .problem, .summary, .summaryAlwaysTold, .readyCheckFailed, .error, .fileNote])
    func everythingForPeopleGoesToStandardErrorUnlessQuiet(kind: RecordOutput.Kind) {
        #expect(destination(kind, quiet: false) == .standardError)
    }

    /// `--quiet` writes only what a person must act on: a problem's call to action, not every failure (D91).
    @Test(arguments: [RecordOutput.Kind.readyCheckFailed, .callToAction, .summaryAlwaysTold, .error, .fileNote])
    func quietStillWritesCallsToActionAndErrors(kind: RecordOutput.Kind) {
        #expect(destination(kind, quiet: true) == .standardError)
    }

    /// Without `--quiet` the problem's own line told it already, mirroring the log: its call to action adds none.
    @Test func aCallToActionIsItsOwnLineOnlyWhenQuiet() {
        #expect(destination(.callToAction, quiet: false) == .nowhere)
        let (output, _, err) = output(quiet: true, isTerminal: false)
        output.tell(.failureEvent, "15:35:31 +90.7s camera stalled: BRIO\n")
        output.tell(.problem, "Camera BRIO: camera stalled\n")
        output.tell(.callToAction, "Disk full\n")
        #expect(err.all == ["Disk full\n"])
    }

    @Test(arguments: [RecordOutput.Kind.banner, .whatWillBeRecorded, .readyCheckPassed, .recordingFolderNotice,
                      .stopMessage, .event, .failureEvent, .problem, .summary])
    func quietWritesNothingElse(kind: RecordOutput.Kind) {
        #expect(destination(kind, quiet: true) == .nowhere)
    }

    /// What our own files dropped or set aside is told on standard error, one line a note, by every command that reads them (D95).
    @Test func theCalibrationNotesAreToldOneLineEachOnStandardError() {
        let err = Collected()
        let writer = StandardErrorWriter(isTerminal: false, width: { 80 }, sink: { err.add($0) })
        tellCalibrationNotes(["one", "two"], to: writer)
        #expect(err.all == ["one\n", "two\n"])
    }

    @Test func theFileNotesAreToldOneLineEachEvenWhenQuiet() {
        let (output, _, err) = output(quiet: true, isTerminal: false)
        tellFileNotes(["one", "two"], category: "recorder", output: output)
        #expect(err.all == ["one\n", "two\n"])
    }

    /// A failure that is an event and a problem is printed once, as its event line (D65).
    @Test func aProblemOfAnEventIsNeverPrinted() {
        #expect(destination(.problemOfAnEvent, quiet: true) == .nowhere)
        #expect(destination(.problemOfAnEvent, quiet: false) == .nowhere)
        let (output, _, err) = output(quiet: false, isTerminal: false)
        output.tell(.failureEvent, "15:35:31 +90.7s audio file writer failed: Razer Seiren V3 Mini (cannot start writing a.mov)\n")
        output.tell(.problemOfAnEvent, "The audio file of Razer Seiren V3 Mini failed: cannot start writing a.mov\n")
        #expect(err.all == ["15:35:31 +90.7s audio file writer failed: Razer Seiren V3 Mini (cannot start writing a.mov)\n"])
    }

    @Test func theReadyCheckAndTheSummaryAreToldByTheirResult() {
        #expect(RecordOutput.Kind.readyCheck(isReady: true) == .readyCheckPassed)
        #expect(RecordOutput.Kind.readyCheck(isReady: false) == .readyCheckFailed)
        #expect(RecordOutput.Kind.summary(endedWithError: false, asksToReportIt: false) == .summary)
        #expect(RecordOutput.Kind.summary(endedWithError: true, asksToReportIt: false) == .summaryAlwaysTold)
        // Its `Report it:` line reaches a `--quiet` run that exits 0 too (D84).
        #expect(RecordOutput.Kind.summary(endedWithError: false, asksToReportIt: true) == .summaryAlwaysTold)
    }

    @Test func theCommandsQuietFlagDecides() throws {
        for (arguments, quiet) in [(["record"], false), (["record", "--quiet"], true)] {
            let record = try #require(try CommandLineInterface.parseAsRoot(arguments) as? CommandLineInterface.Record)
            let err = Collected()
            let output = RecordOutput(
                record: record, standardOutput: { _ in }, standardError: StandardErrorWriter(isTerminal: false, width: { 80 }, sink: { err.add($0) }))
            output.tell(.banner, "banner\n")
            #expect(err.all == (quiet ? [] : ["banner\n"]))
        }
    }

    @Test func tellDeliversToTheDestination() {
        for quiet in [false, true] {
            let (output, out, err) = output(quiet: quiet, isTerminal: false)
            output.tell(.recordingFolder, "/folder")
            output.tell(.banner, "banner\n")
            output.tell(.error, "Error: x\n")
            #expect(out.all == ["/folder"])
            #expect(err.all == (quiet ? ["Error: x\n"] : ["banner\n", "Error: x\n"]))
        }
    }

    @Test func theStatusLineIsDrawnOnATerminalWhileRecordingAndNotQuiet() {
        let (output, _, err) = output(quiet: false)
        output.drawStatusLine(isStopping: false) { "one" }
        #expect(err.all == ["\rone\u{1B}[K"])
    }

    @Test func noStatusLineWhenQuietStoppingOrNotATerminal() {
        for (quiet, isTerminal, isStopping) in [(true, true, false), (false, true, true), (false, false, false)] {
            let (output, _, err) = output(quiet: quiet, isTerminal: isTerminal)
            output.drawStatusLine(isStopping: isStopping) { Issue.record("the text is built for nothing"); return "" }
            #expect(err.all.isEmpty)
        }
    }

    @Test func endingTheStatusLineClearsIt() {
        let (output, _, err) = output(quiet: false)
        output.drawStatusLine(isStopping: false) { "one" }
        output.endStatusLine()
        output.tell(.summary, "summary\n")
        #expect(err.all == ["\rone\u{1B}[K", "\r\u{1B}[K", "summary\n"])
    }
}
