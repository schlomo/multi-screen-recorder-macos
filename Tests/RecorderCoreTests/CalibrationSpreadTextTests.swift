import Testing
@testable import RecorderCore

@Suite struct CalibrationSpreadTextTests {
    /// The `--debug` line's delay of an even number of flashes is the mean of the two middle ones.
    @Test func theMedianOfAnEvenNumberOfFlashesIsTheMeanOfTheMiddleTwo() {
        let text = CalibrationMeasurement.spreadText(of: [10.1, 20.3], after: [10, 20])
        #expect(text == "the delay is 0.2000 s, the median of 2 flashes, from 0.1000 to 0.3000 s", "\(text)")
    }
}
