import EndToEndLogic
import Testing

struct RecordingAudioSkipTests {
    private func decide(lastRun: String? = nil, spread: Double? = 0, marksHeard: Bool = true, moved: String? = nil, rigMoved: Bool = false)
        -> RecordingAudioSkip {
        RecordingAudioSkip.decide(lastRunSkipped: lastRun, relaySpread: spread, marksHeard: marksHeard, movedClick: moved, rigMoved: rigMoved)
    }

    @Test func withoutTheRigsEvidenceBothAreJudged() {
        #expect(decide() == RecordingAudioSkip(clickLineUp: nil, lipSync: nil, byTheRecording: false))
        #expect(decide(spread: nil) == RecordingAudioSkip(clickLineUp: nil, lipSync: nil, byTheRecording: false))
        // A moved click without the rig's evidence may be the recorder's.
        #expect(decide(moved: "a click moved") == RecordingAudioSkip(clickLineUp: nil, lipSync: nil, byTheRecording: false))
    }

    /// The last calibration run's skip skips both, and an extra recording, on the same values, cannot cure it.
    @Test func aSkippedLastRunSkipsBothButIsNotTheRecordingsOwn() {
        let skip = decide(lastRun: "the VM's audio shifted", spread: 0.05, marksHeard: false)
        #expect(skip.clickLineUp == "the last calibration run's microphone not judged (the VM's audio shifted)")
        #expect(skip.lipSync == skip.clickLineUp)
        #expect(!skip.byTheRecording)
    }

    /// The relay's copies are the loopback device's clicks, so a varied relay delay moves what lip sync judges too,
    /// whether or not the marks were heard.
    @Test(arguments: [true, false]) func aVariedRelayDelaySkipsBoth(marksHeard: Bool) {
        let skip = decide(spread: 0.0486, marksHeard: marksHeard)
        #expect(skip.clickLineUp == "the relay's sounds' delays varied 48.6 ms during the recording")
        #expect(skip.lipSync == skip.clickLineUp)
        #expect(skip.byTheRecording)
    }

    /// Only the click line-up needs the tap offset the marks measure.
    @Test func marksNotHeardAlikeSkipOnlyTheClickLineUp() {
        let skip = decide(marksHeard: false)
        #expect(skip.clickLineUp == "the audio relay's tap did not hear its marks alike (marks-recording.out)")
        #expect(skip.lipSync == nil)
        #expect(skip.byTheRecording)
    }

    @Test func aMovedClickWithTheRigsEvidenceSkipsBoth() {
        let skip = decide(moved: "a click moved by +32.0 ms", rigMoved: true)
        #expect(skip.clickLineUp == "the VM's audio shifted during the recording (a click moved by +32.0 ms; the relay's stamps or the tap offset moved too)")
        #expect(skip.lipSync == skip.clickLineUp)
        #expect(skip.byTheRecording)
    }
}
