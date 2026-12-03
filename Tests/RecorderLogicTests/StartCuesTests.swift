import Testing
@testable import RecorderLogic

@Suite struct StartCuesTests {
    @Test func everyRecordedScreenShowsTheStartingSignUntilTheCommonStart() {
        let cues = StartCues(recorded: [1, 2])
        #expect(cues.cue(on: 1, at: 5) == .startingSign)
        #expect(cues.cue(on: 2, at: 5) == .startingSign)
        #expect(cues.cue(on: 3, at: 5) == nil)
    }

    @Test func theScreensRecordedAtTheCommonStartShowTheGreenDotForItsLength() {
        var cues = StartCues(recorded: [1, 2])
        cues.commonStartPassed(recorded: [1, 3], at: 10)
        #expect(cues.cue(on: 1, at: 10) == .greenDot)
        #expect(cues.cue(on: 3, at: 10 + StartCues.greenDotLength - 0.01) == .greenDot)
        #expect(cues.cue(on: 2, at: 10) == nil)
        #expect(cues.cue(on: 1, at: 10 + StartCues.greenDotLength) == nil)
        #expect(StartCues.greenDotLength == 2)
    }

    @Test func aScreenAddedAfterTheCommonStartShowsNoCue() {
        var cues = StartCues(recorded: [1])
        cues.commonStartPassed(recorded: [1], at: 10)
        #expect(cues.cue(on: 2, at: 10.5) == nil)
    }

    @Test func aRecordingStoppedBeforeTheCommonStartShowsNoCue() {
        var cues = StartCues(recorded: [1])
        cues.stopped()
        #expect(cues.cue(on: 1, at: 5) == nil)
        cues.commonStartPassed(recorded: [1], at: 10)
        #expect(cues.cue(on: 1, at: 10) == nil)
    }

    @Test func theCommonStartPassesOnce() {
        var cues = StartCues(recorded: [1])
        cues.commonStartPassed(recorded: [1], at: 10)
        cues.commonStartPassed(recorded: [1, 2], at: 11)
        #expect(cues.cue(on: 2, at: 11) == nil)
        #expect(cues.cue(on: 1, at: 11.5) == .greenDot)
    }

    @Test func theGreenDotFadesWithinItsLength() {
        #expect(StartCues.greenDotFadeIn + StartCues.greenDotFadeOut < StartCues.greenDotLength)
    }
}
