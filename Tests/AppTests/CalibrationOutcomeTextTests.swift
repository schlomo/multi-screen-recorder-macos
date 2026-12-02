import RecorderCore
import RecorderLogic
import Testing
@testable import msr

/// What a calibration run tells about its result (D94).
@Suite struct CalibrationOutcomeTextTests {
    private let measured = Calibration(
        cameras: [.init(uniqueID: "Osmo", name: "OsmoPocket4P", format: "1920×1080 at 30 fps", pictureDelay: 0.2064, measured: "2026-12-02")],
        microphones: [.init(uid: "Razer", name: "Razer Seiren V3 Mini", audioInputDelay: 0.019, measured: "2026-12-02")])

    @Test func eachValueAndWhatWasNotMeasuredWithWhy() {
        let outcome = CalibrationOutcome(
            calibration: measured, camerasNotMeasured: ["FaceTime HD Camera"], microphonesNotMeasured: ["CalDigit"], tonesPlayed: true)
        #expect(outcome.text == """
            OsmoPocket4P: picture 206 ms late
            Razer Seiren V3 Mini: sound 19 ms late
            Not measured, saw no flash, or not 0 to 400 ms after it: FaceTime HD Camera. Point it at a screen and calibrate again.
            Not measured, heard no calibration tone: CalDigit.

            """)
    }

    @Test func microphonesWithoutCalibrationTonesPlayedAreToldWhy() {
        let outcome = CalibrationOutcome(
            calibration: Calibration(), camerasNotMeasured: [], microphonesNotMeasured: ["Razer Seiren V3 Mini"], tonesPlayed: false)
        #expect(outcome.text == "Not measured, no calibration tone is played on a speaker that is not built in or wired: Razer Seiren V3 Mini.\n")
    }
}
