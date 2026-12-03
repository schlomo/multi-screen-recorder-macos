import Foundation
import Testing
@testable import RecorderLogic

@Suite struct CalibrationTests {
    static let portrait = CameraFormat(size: FrameSize(width: 1080, height: 1920), maxFramesPerSecond: 30)
    static let landscape = CameraFormat(size: FrameSize(width: 1920, height: 1080), maxFramesPerSecond: 30)
    static let osmo = Calibration.Camera(
        uniqueID: "Osmo", name: "OsmoPocket4P", format: portrait.description, pictureDelay: 0.185, measured: "2026-12-02")
    static let razer = Calibration.Microphone(uid: "Razer", name: "Razer Seiren V3 Mini", audioInputDelay: 0.004, measured: "2026-12-02")

    @Test func aCameraHasItsPictureDelayOnlyInTheFormatItWasMeasuredIn() {
        let calibration = Calibration(cameras: [Self.osmo])
        #expect(calibration.pictureDelay(uniqueID: "Osmo", format: Self.portrait) == 0.185)
        #expect(calibration.pictureDelay(uniqueID: "Osmo", format: Self.landscape) == nil)
        #expect(calibration.pictureDelay(uniqueID: "BRIO", format: Self.portrait) == nil)
    }

    @Test func aCameraIsCalibratedChangedOrNeverCalibrated() {
        let calibration = Calibration(cameras: [Self.osmo])
        #expect(calibration.state(uniqueID: "Osmo", format: Self.portrait) == .calibrated(Self.osmo))
        #expect(calibration.state(uniqueID: "Osmo", format: Self.landscape) == .setupChanged(Self.osmo))
        #expect(calibration.state(uniqueID: "BRIO", format: Self.portrait) == .never)
    }

    @Test func theButtonShowsTheWorstStateOfTheCamerasRecorded() {
        let changed = Calibration.CameraState.setupChanged(Self.osmo)
        #expect(Calibration.Urgency(of: []) == nil)
        #expect(Calibration.Urgency(of: [.calibrated(Self.osmo)]) == .calibrated)
        #expect(Calibration.Urgency(of: [.calibrated(Self.osmo), changed]) == .recommended)
        #expect(Calibration.Urgency(of: [changed, .never]) == .needed)
    }

    @Test func aNewRunReplacesTheValuesItMeasuredAndKeepsTheRest() {
        let brio = Calibration.Camera(uniqueID: "BRIO", name: "Logitech BRIO", format: Self.landscape.description, pictureDelay: 0.04, measured: "2026-12-01")
        let osmoAgain = Calibration.Camera(uniqueID: "Osmo", name: "OsmoPocket4P", format: Self.portrait.description, pictureDelay: 0.19, measured: "2026-12-03")
        let osmoLandscape = Calibration.Camera(uniqueID: "Osmo", name: "OsmoPocket4P", format: Self.landscape.description, pictureDelay: 0.2, measured: "2026-12-03")
        let earlier = Calibration(cameras: [Self.osmo, brio], microphones: [Self.razer])
        let merged = earlier.merging(Calibration(cameras: [osmoAgain, osmoLandscape]))
        #expect(merged.cameras == [brio, osmoAgain, osmoLandscape])
        #expect(merged.microphones == [Self.razer])
    }

    @Test func itRoundTripsAsReadableJSON() throws {
        let calibration = Calibration(cameras: [Self.osmo], microphones: [Self.razer])
        #expect(try Calibration(json: calibration.jsonData()) == calibration)
        #expect(try Calibration(json: Data("{}".utf8)) == Calibration())
        #expect(String(decoding: try calibration.jsonData(), as: UTF8.self).contains(#""pictureDelay" : 0.185"#))
    }

    /// A value outside what a calibration run keeps cannot be read, rather than be applied or skipped silently (D94).
    @Test(arguments: [
        (Calibration(cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: 0.41, measured: "d")]),
         "Osmo: picture delay 0.41 s, not 0 to 400 ms; delete the calibration file and calibrate again"),
        (Calibration(cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: 1e17, measured: "d")]),
         "Osmo: picture delay 1e+17 s, not 0 to 400 ms; delete the calibration file and calibrate again"),
        (Calibration(cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: -0.001, measured: "d")]),
         "Osmo: picture delay -0.001 s, not 0 to 400 ms; delete the calibration file and calibrate again"),
        (Calibration(microphones: [.init(uid: "R", name: "Razer", audioInputDelay: 0.81, measured: "d")]),
         "Razer: audio input delay 0.81 s, not -20 to 800 ms; delete the calibration file and calibrate again"),
        (Calibration(microphones: [.init(uid: "R", name: "Razer", audioInputDelay: -0.021, measured: "d")]),
         "Razer: audio input delay -0.021 s, not -20 to 800 ms; delete the calibration file and calibrate again"),
        (Calibration(systemAudio: .init(delay: 0.21, measured: "d")),
         "System audio: system audio delay 0.21 s, not -100 to 200 ms; delete the calibration file and calibrate again"),
        (Calibration(systemAudio: .init(delay: -0.11, measured: "d")),
         "System audio: system audio delay -0.11 s, not -100 to 200 ms; delete the calibration file and calibrate again"),
    ])
    func aValueOutOfRangeCannotBeRead(calibration: Calibration, problem: String) throws {
        #expect(throws: Calibration.OutOfRange(problem: problem)) { try Calibration(json: calibration.jsonData()) }
    }

    @Test func valuesAtTheRangesEdgesAreRead() throws {
        let edges = Calibration(
            cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: 0, measured: "d"),
                      .init(uniqueID: "B", name: "BRIO", format: "f", pictureDelay: 0.4, measured: "d")],
            microphones: [.init(uid: "R", name: "Razer", audioInputDelay: -0.02, measured: "d"),
                          .init(uid: "O", name: "Osmo", audioInputDelay: 0.8, measured: "d")])
        #expect(try Calibration(json: edges.jsonData()) == edges)
    }

    @Test func aMicrophoneHasItsAudioInputDelay() {
        let calibration = Calibration(microphones: [Self.razer])
        #expect(calibration.audioInputDelay(uid: "Razer") == 0.004)
        #expect(calibration.audioInputDelay(uid: "BRIO") == nil)
    }

    /// The system audio's delay against the screens is kept beside the cameras and microphones; a file without it, as
    /// an older one, has the system audio not calibrated (D94).
    @Test func theSystemAudioHasItsDelayWhenCalibrated() throws {
        let calibrated = Calibration(systemAudio: .init(delay: -0.034, measured: "2026-12-03"))
        #expect(calibrated.audioInputDelay(of: .systemAudio) == -0.034)
        #expect(Calibration(microphones: [Self.razer]).audioInputDelay(of: .input("Razer")) == 0.004)
        #expect(Calibration().audioInputDelay(of: .systemAudio) == nil)
        #expect(try Calibration(json: calibrated.jsonData()) == calibrated)
        #expect(String(decoding: try Calibration().jsonData(), as: UTF8.self).contains("systemAudio") == false)
        #expect(Calibration(microphones: [Self.razer]).merging(calibrated).systemAudio == calibrated.systemAudio)
        #expect(calibrated.merging(Calibration(microphones: [Self.razer])).systemAudio == calibrated.systemAudio)
        #expect(Calibration.systemAudioDelays == -CalibrationAnalysis.earliest...0.2)
    }
}
