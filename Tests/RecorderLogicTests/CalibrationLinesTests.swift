import Testing
@testable import RecorderLogic

/// Which of the recorder's lines a calibration run tells (D94).
@Suite struct CalibrationLinesTests {
    @Test func aFailureEventLineIsToldAndOtherEventLinesAreNot() {
        #expect(CalibrationLines.told(eventLine: "screen stream failed: x", isFailure: true) == "screen stream failed: x")
        #expect(CalibrationLines.told(eventLine: "screen connected: x", isFailure: false) == nil)
    }

    @Test func aProblemIsToldUnlessAnEventLineTellsIt() {
        let problem = RecordingProblem(at: 0, problem: "The camera stalled", error: nil)
        #expect(CalibrationLines.told(problem: problem, ofAnEvent: false) == "The camera stalled")
        #expect(CalibrationLines.told(problem: problem, ofAnEvent: true) == nil)
    }
}
