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
            calibration: measured, flashesAgreeing: ["Osmo": 9], tonesAgreeing: ["Razer": 10], flashesShown: 10, tonesAimed: 10,
            camerasNotMeasured: [NotMeasured("FaceTime HD Camera"), NotMeasured("BRIO", best: .init(delay: 0.0813, agreeing: 4))],
            microphonesNotMeasured: [NotMeasured("CalDigit", best: .init(delay: 0.7302, agreeing: 1))])
        #expect(outcome.text == """
            OsmoPocket4P: picture 206 ms late, 9 of 10 flashes agree
            Razer Seiren V3 Mini: sound 19 ms late, 10 of 10 calibration tones agree
            Not measured, fewer than 6 of 10 flashes agree within a frame, or not 0 to 400 ms after them: FaceTime HD Camera (none found), BRIO (4 agree at 81 ms). Point it at a screen and calibrate again.
            Not measured, fewer than 6 of 10 calibration tones agree within a frame, or not -20 to 800 ms after them: CalDigit (1 agrees at 730 ms).

            """)
    }

    @Test func microphonesWithoutCalibrationTonesPlayedAreToldWhy() {
        let outcome = CalibrationOutcome(
            calibration: Calibration(), flashesShown: 10, tonesAimed: 0, camerasNotMeasured: [],
            microphonesNotMeasured: [NotMeasured("Razer Seiren V3 Mini")])
        #expect(outcome.text == "Not measured, no calibration tone is played on a speaker that is not built in or wired: Razer Seiren V3 Mini.\n")
    }
}
