import EndToEndLogic
import Testing

struct RecordingRigSkipTests {
    private func decide(fault: String? = nil, lastRun: String? = nil, spread: Double? = 0, marksHeard: Bool = true,
                        moved: String? = nil, rigMoved: Bool = false) -> RecordingRigSkip {
        RecordingRigSkip.decide(fault: fault, lastRunSkipped: lastRun, relaySpread: spread, marksHeard: marksHeard,
                                movedClick: moved, rigMoved: rigMoved)
    }

    private let judged = RecordingRigSkip(clickLineUp: nil, playedClicks: nil, byTheRecording: false)

    @Test func withoutTheRigsEvidenceBothAreJudged() {
        #expect(decide() == judged)
        #expect(decide(spread: nil) == judged)
        #expect(decide(spread: AudioShift.limit) == judged)
        // A moved click without the rig's evidence may be the recorder's; the rig's evidence without a moved click is none.
        #expect(decide(moved: "a click moved") == judged)
        #expect(decide(rigMoved: true) == judged)
    }

    /// A fault of the system audio file (the recorder's) or of the flash helper's output fails the click line-up,
    /// never a skip, whatever the rig's evidence, and no extra recording follows; the played clicks are still skipped on the last
    /// run's skip or a varied relay delay. With a fault the caller has no marks' verdict (`marksHeard` false).
    @Test func aFaultFailsTheClickLineUpFirstAndIsNeverASkip() {
        let fault = "no audio in the system audio file"
        let alone = decide(fault: fault, marksHeard: false)
        #expect(alone == RecordingRigSkip(clickLineUp: nil, playedClicks: nil, byTheRecording: false, failure: fault))
        #expect(decide(fault: fault, moved: "a click moved", rigMoved: true) == alone)
        let withEvidence = decide(fault: fault, lastRun: "the VM's audio shifted", spread: 0.05, marksHeard: false)
        #expect(withEvidence.failure == fault && withEvidence.clickLineUp == nil && !withEvidence.byTheRecording)
        #expect(withEvidence.playedClicks == RecordingRigSkip.lastRunReason("the VM's audio shifted"))
        let varied = decide(fault: fault, spread: 0.05)
        #expect(varied.failure == fault && varied.playedClicks == "the relay's sounds' delays varied 50.0 ms during the recording" && !varied.byTheRecording)
    }

    /// The relay's varied delays name the skip when a click also moved with the rig's evidence.
    @Test func aVariedRelayDelayIsNamedBeforeAMovedClick() {
        let skip = decide(spread: 0.05, moved: "a click moved", rigMoved: true)
        #expect(skip.clickLineUp == "the relay's sounds' delays varied 50.0 ms during the recording")
    }

    /// The last calibration run's skip skips both, and an extra recording, on the same values, cannot cure it.
    @Test func aSkippedLastRunSkipsBothButIsNotTheRecordingsOwn() {
        let skip = decide(lastRun: "the VM's audio shifted", spread: 0.05, marksHeard: false)
        #expect(skip.clickLineUp == "the last calibration run's microphone not judged (the VM's audio shifted)")
        #expect(skip.clickLineUp == RecordingRigSkip.lastRunReason("the VM's audio shifted"))
        #expect(skip.playedClicks == skip.clickLineUp)
        #expect(!skip.byTheRecording)
    }

    /// The relay's copies are the loopback device's clicks, so a varied relay delay moves the played clicks too,
    /// whether or not the marks were heard.
    @Test(arguments: [true, false]) func aVariedRelayDelaySkipsBoth(marksHeard: Bool) {
        let skip = decide(spread: 0.0486, marksHeard: marksHeard)
        #expect(skip.clickLineUp == "the relay's sounds' delays varied 48.6 ms during the recording")
        #expect(skip.playedClicks == skip.clickLineUp)
        #expect(skip.byTheRecording)
    }

    /// Only the click line-up needs the tap offset the marks measure; the played clicks need none.
    @Test func marksNotHeardAlikeSkipOnlyTheClickLineUp() {
        let skip = decide(marksHeard: false)
        #expect(skip.clickLineUp == "the audio relay's tap did not hear its marks alike (marks-recording.out)")
        #expect(skip.playedClicks == nil)
        #expect(skip.byTheRecording)
    }

    @Test func aMovedClickWithTheRigsEvidenceSkipsBoth() {
        let skip = decide(moved: "a click moved by +32.0 ms", rigMoved: true)
        #expect(skip.clickLineUp == "the VM's audio shifted during the recording (a click moved by +32.0 ms; the relay's stamps or the tap offset moved too)")
        #expect(skip.playedClicks == skip.clickLineUp)
        #expect(skip.byTheRecording)
    }

    /// A calibration run's microphone: a relay that copied no sound fails before anything else, as a deaf tap hears
    /// neither the marks nor the tones; then marks not heard alike, then a varied relay delay, skip as the rig's.
    @Test func aCalibrationRunsMicrophoneFailsOnNoCopyBeforeItsMarksSkip() {
        func of(tap: Bool, copied: Bool, delay: Bool) -> MicrophoneRunEvidence {
            MicrophoneRunEvidence.of(tapOffsetMeasured: tap, copiedAnySound: copied, relayDelayMeasured: delay)
        }
        #expect(of(tap: true, copied: true, delay: true) == .judged)
        #expect(of(tap: false, copied: false, delay: false) == .copiedNoSound)
        #expect(of(tap: true, copied: false, delay: false) == .copiedNoSound)
        #expect(of(tap: false, copied: true, delay: false) == .skipped(.marksUnheard))
        #expect(of(tap: false, copied: true, delay: true) == .skipped(.marksUnheard))
        #expect(of(tap: true, copied: true, delay: false) == .skipped(.relayDelayVaried))
        #expect(of(tap: true, copied: false, delay: true) == .copiedNoSound)
        #expect(of(tap: false, copied: false, delay: true) == .copiedNoSound)
    }
}
