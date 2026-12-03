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

    @Test func aCameraIsOnFullCalibrationOnlyInTheFormatItWasMeasuredIn() {
        let calibration = Calibration(cameras: [Self.osmo])
        #expect(calibration.state(uniqueID: "Osmo", format: Self.portrait) == .full(value: "picture delay 185 ms", measured: "2026-12-02"))
        #expect(calibration.state(uniqueID: "Osmo", format: Self.landscape) == .setupChanged(format: Self.portrait.description))
        #expect(calibration.state(uniqueID: "BRIO", format: Self.portrait) == .basic)
    }

    @Test func anAudioInputAndTheSystemAudioAreOnFullCalibrationWithTheirValue() {
        let calibration = Calibration(microphones: [Self.razer], systemAudio: .init(delay: -0.034, measured: "2026-12-03"))
        #expect(calibration.state(inputUID: "Razer") == .full(value: "audio input delay 4 ms", measured: "2026-12-02"))
        #expect(calibration.state(inputUID: "Other") == .basic)
        #expect(calibration.systemAudioState == .full(value: "system audio delay -34 ms", measured: "2026-12-03"))
        #expect(Calibration().systemAudioState == .basic)
    }

    @Test func aStateSaysItsLevelInWords() {
        #expect(Calibration.State.full(value: "picture delay 184 ms", measured: "2026-12-03").text
            == "full calibration (picture delay 184 ms, measured 2026-12-03)")
        #expect(Calibration.State.setupChanged(format: "1920×1080 at 30 fps").text
            == "basic calibration (measured in 1920×1080 at 30 fps, calibrate again)")
        #expect(Calibration.State.basic.text == "basic calibration")
    }

    @Test func aStateSaysItsLevelShortForTheTooltip() {
        #expect(Calibration.State.full(value: "picture delay 184 ms", measured: "2026-12-03").shortText == "full, 184 ms")
        #expect(Calibration.State.full(value: "system audio delay -34 ms", measured: "2026-12-03").shortText == "full, -34 ms")
        #expect(Calibration.State.setupChanged(format: "1920×1080 at 30 fps").shortText == "basic sync, format changed")
        #expect(Calibration.State.basic.shortText == "basic sync")
    }

    /// Neutral unless every source is on full calibration (green) or a source's setup changed (yellow); never red.
    @Test func theButtonShowsWhereTheSourcesRecordedStand() {
        let full = Calibration.State.full(value: "v", measured: "d")
        let changed = Calibration.State.setupChanged(format: "f")
        #expect(Calibration.Level(of: []) == nil)
        #expect(Calibration.Level(of: [full]) == .full)
        #expect(Calibration.Level(of: [full, full]) == .full)
        #expect(Calibration.Level(of: [.basic]) == .basic)
        #expect(Calibration.Level(of: [.basic, .basic]) == .basic)
        #expect(Calibration.Level(of: [full, .basic]) == .partlyFull)
        #expect(Calibration.Level(of: [full, changed]) == .setupChanged)
        #expect(Calibration.Level(of: [changed]) == .setupChanged)
        #expect(Calibration.Level(of: [changed, .basic]) == .basic)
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
        #expect(try Calibration.read(json: calibration.jsonData()) == .init(calibration: calibration, notes: []))
        #expect(try Calibration.read(json: Data("{}".utf8)).calibration == Calibration())
        #expect(String(decoding: try calibration.jsonData(), as: UTF8.self).contains(#""pictureDelay" : 0.185"#))
    }

    /// A value outside what a calibration run keeps drops its entry and names it; the rest is kept (D95).
    @Test(arguments: [
        (Calibration(cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: 0.41, measured: "d")]),
         "Calibration of Osmo dropped: its picture delay 0.41 s is not 0 to 400 ms; calibrate again"),
        (Calibration(cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: 1e17, measured: "d")]),
         "Calibration of Osmo dropped: its picture delay 1e+17 s is not 0 to 400 ms; calibrate again"),
        (Calibration(cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: -0.001, measured: "d")]),
         "Calibration of Osmo dropped: its picture delay -0.001 s is not 0 to 400 ms; calibrate again"),
        (Calibration(microphones: [.init(uid: "R", name: "Razer", audioInputDelay: 0.81, measured: "d")]),
         "Calibration of Razer dropped: its audio input delay 0.81 s is not -20 to 800 ms; calibrate again"),
        (Calibration(microphones: [.init(uid: "R", name: "Razer", audioInputDelay: -0.021, measured: "d")]),
         "Calibration of Razer dropped: its audio input delay -0.021 s is not -20 to 800 ms; calibrate again"),
        (Calibration(systemAudio: .init(delay: 0.21, measured: "d")),
         "Calibration of the system audio dropped: its system audio delay 0.21 s is not -100 to 200 ms; calibrate again"),
        (Calibration(systemAudio: .init(delay: -0.11, measured: "d")),
         "Calibration of the system audio dropped: its system audio delay -0.11 s is not -100 to 200 ms; calibrate again"),
    ])
    func aValueOutOfRangeDropsItsEntry(calibration: Calibration, note: String) throws {
        let read = try Calibration.read(json: calibration.jsonData())
        #expect(read.calibration == Calibration())
        #expect(read.notes == [note])
    }

    @Test func theEntriesAroundADroppedOneAreKeptAndApplied() throws {
        let bad = Calibration.Camera(uniqueID: "B", name: "BRIO", format: "f", pictureDelay: 2, measured: "d")
        let calibration = Calibration(cameras: [Self.osmo, bad], microphones: [Self.razer], systemAudio: .init(delay: 0.01, measured: "d"))
        let read = try Calibration.read(json: calibration.jsonData())
        #expect(read.calibration == Calibration(cameras: [Self.osmo], microphones: [Self.razer], systemAudio: .init(delay: 0.01, measured: "d")))
        #expect(read.notes == ["Calibration of BRIO dropped: its picture delay 2.0 s is not 0 to 400 ms; calibrate again"])
    }

    @Test func anEntryThatDoesNotDecodeIsDroppedByItsNameOrItsKind() throws {
        let json = #"""
        {"cameras": [{"uniqueID": "X", "name": "Webcam", "format": "f", "pictureDelay": "slow", "measured": "d"}, 5],
         "microphones": [{"name": "Razer"}],
         "systemAudio": {"delay": "x"}}
        """#
        let read = try Calibration.read(json: Data(json.utf8))
        #expect(read.calibration == Calibration())
        #expect(read.notes == [
            "Calibration of Webcam dropped: its pictureDelay has the wrong type; calibrate again",
            "Calibration of a camera dropped: it is not an object; calibrate again",
            "Calibration of Razer dropped: its uid is missing; calibrate again",
            "Calibration of the system audio dropped: its delay has the wrong type; calibrate again",
        ])
    }

    /// Unknown entries are reported apart: the file layer names them only once the file is cleaned.
    @Test func anUnknownEntryIsReportedApartFromTheNotes() throws {
        let clean = try Calibration.read(json: Data(#"{"future": 1}"#.utf8))
        #expect(clean.notes.isEmpty)
        #expect(clean.unknownKeys == ["future"])
        let damaged = try Calibration.read(json: Data(#"{"future": 1, "cameras": [5]}"#.utf8))
        #expect(damaged.notes == ["Calibration of a camera dropped: it is not an object; calibrate again"])
        #expect(damaged.unknownKeys == ["future"])
    }

    @Test func aFileThatIsNoCalibrationObjectCannotBeRead() {
        #expect(throws: (any Error).self) { try Calibration.read(json: Data("not json".utf8)) }
        #expect(throws: (any Error).self) { try Calibration.read(json: Data("[]".utf8)) }
    }

    /// A list of the wrong type drops that list only: the others are applied (D95).
    @Test func aListOfTheWrongTypeIsDroppedAndTheOthersAreKept() throws {
        let json = #"{"cameras": 3, "microphones": [{"uid": "Razer", "name": "Razer Seiren V3 Mini", "audioInputDelay": 0.004, "measured": "2026-12-02"}]}"#
        let read = try Calibration.read(json: Data(json.utf8))
        #expect(read.calibration == Calibration(microphones: [Self.razer]))
        #expect(read.notes == ["Calibration of the cameras dropped: it is not a list; calibrate again"])
    }

    @Test func valuesAtTheRangesEdgesAreRead() throws {
        let edges = Calibration(
            cameras: [.init(uniqueID: "O", name: "Osmo", format: "f", pictureDelay: 0, measured: "d"),
                      .init(uniqueID: "B", name: "BRIO", format: "f", pictureDelay: 0.4, measured: "d")],
            microphones: [.init(uid: "R", name: "Razer", audioInputDelay: -0.02, measured: "d"),
                          .init(uid: "O", name: "Osmo", audioInputDelay: 0.8, measured: "d")])
        #expect(try Calibration.read(json: edges.jsonData()).calibration == edges)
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
        #expect(calibrated.delay(of: .systemAudio) == -0.034)
        #expect(Calibration(microphones: [Self.razer]).delay(of: .input("Razer")) == 0.004)
        #expect(Calibration().delay(of: .systemAudio) == nil)
        #expect(try Calibration.read(json: calibrated.jsonData()).calibration == calibrated)
        #expect(String(decoding: try Calibration().jsonData(), as: UTF8.self).contains("systemAudio") == false)
        #expect(Calibration(microphones: [Self.razer]).merging(calibrated).systemAudio == calibrated.systemAudio)
        #expect(calibrated.merging(Calibration(microphones: [Self.razer])).systemAudio == calibrated.systemAudio)
        #expect(Calibration.systemAudioDelays == -CalibrationAnalysis.earliest...0.2)
    }
}
