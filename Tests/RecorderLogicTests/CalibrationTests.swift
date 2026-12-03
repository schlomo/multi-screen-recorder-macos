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
        #expect(calibration.level(uniqueID: "Osmo", format: Self.portrait) == .full(value: "picture delay 185 ms", measured: "2026-12-02"))
        #expect(calibration.level(uniqueID: "Osmo", format: Self.landscape) == .setupChanged(format: Self.portrait.description))
        #expect(calibration.level(uniqueID: "BRIO", format: Self.portrait) == .basic)
    }

    @Test func anAudioInputAndTheSystemAudioAreOnFullCalibrationWithTheirValue() {
        let calibration = Calibration(microphones: [Self.razer], systemAudio: .init(delay: -0.034, measured: "2026-12-03"))
        #expect(calibration.level(inputUID: "Razer") == .full(value: "audio input delay 4 ms", measured: "2026-12-02"))
        #expect(calibration.level(inputUID: "Other") == .basic)
        #expect(calibration.systemAudioLevel == .full(value: "system audio delay -34 ms", measured: "2026-12-03"))
        #expect(Calibration().systemAudioLevel == .basic)
    }

    @Test func aLevelSaysItselfInWords() {
        #expect(Calibration.Level.full(value: "picture delay 184 ms", measured: "2026-12-03").text
            == "full calibration (picture delay 184 ms, measured 2026-12-03)")
        #expect(Calibration.Level.setupChanged(format: "1920×1080 at 30 fps").text
            == "basic sync (measured in 1920×1080 at 30 fps, calibrate again)")
        #expect(Calibration.Level.basic.text == "basic sync")
        #expect(Calibration.Level.heardNothing.text == "basic sync (the last calibration heard nothing from it)")
    }

    @Test func aLevelSaysItselfShortForTheTooltip() {
        #expect(Calibration.Level.full(value: "picture delay 184 ms", measured: "2026-12-03").shortText == "full, 184 ms")
        #expect(Calibration.Level.full(value: "system audio delay -34 ms", measured: "2026-12-03").shortText == "full, -34 ms")
        #expect(Calibration.Level.setupChanged(format: "1920×1080 at 30 fps").shortText == "basic sync, format changed")
        #expect(Calibration.Level.basic.shortText == "basic sync")
        #expect(Calibration.Level.heardNothing.shortText == "basic sync, heard nothing")
    }

    /// Neutral unless every source is on full calibration (green) or a source's setup changed (yellow); never red.
    @Test func theButtonShowsWhereTheSourcesRecordedStand() {
        let full = Calibration.Level.full(value: "v", measured: "d")
        let changed = Calibration.Level.setupChanged(format: "f")
        #expect(Calibration.Summary(of: []) == nil)
        #expect(Calibration.Summary(of: [full]) == .full)
        #expect(Calibration.Summary(of: [full, full]) == .full)
        #expect(Calibration.Summary(of: [.basic]) == .basic)
        #expect(Calibration.Summary(of: [.basic, .basic]) == .basic)
        #expect(Calibration.Summary(of: [full, .basic]) == .partlyFull)
        #expect(Calibration.Summary(of: [full, changed]) == .setupChanged)
        #expect(Calibration.Summary(of: [changed]) == .setupChanged)
        #expect(Calibration.Summary(of: [changed, .basic]) == .basic)
    }

    /// An audio input the last run heard no calibration tone from, a line-in with nothing playing into it, is not
    /// measurable: it does not keep the button from green, whatever else is recorded.
    @Test func anInputThatHeardNothingDoesNotCountAgainstGreen() {
        let full = Calibration.Level.full(value: "v", measured: "d")
        let changed = Calibration.Level.setupChanged(format: "f")
        #expect(Calibration.Summary(of: [full, .heardNothing]) == .full)
        #expect(Calibration.Summary(of: [.basic, .heardNothing]) == .basic)
        #expect(Calibration.Summary(of: [full, .basic, .heardNothing]) == .partlyFull)
        #expect(Calibration.Summary(of: [full, changed, .heardNothing]) == .setupChanged)
        // With nothing measurable recorded nothing is on full calibration: plain, never green.
        #expect(Calibration.Summary(of: [.heardNothing]) == .basic)
    }

    @Test func aMicrophoneTheLastRunHeardNothingFromIsAtThatLevelAndAMeasurementReplacesIt() {
        let silent = Calibration.Microphone.notMeasurable(uid: "Dock", name: "CalDigit Line In", measured: "2026-12-03")
        let calibration = Calibration(microphones: [Self.razer, silent])
        #expect(calibration.level(inputUID: "Dock") == .heardNothing)
        #expect(calibration.audioInputDelay(uid: "Dock") == nil)
        #expect(calibration.level(inputUID: "Razer") == .full(value: "audio input delay 4 ms", measured: "2026-12-02"))
        let measured = Calibration.Microphone(uid: "Dock", name: "CalDigit Line In", audioInputDelay: 0.03, measured: "2026-12-04")
        #expect(calibration.merging(Calibration(microphones: [measured])).microphones == [Self.razer, measured])
    }

    @Test func aNotMeasurableEntryNeverReplacesAMeasuredOne() {
        let silent = Calibration.Microphone.notMeasurable(uid: "Razer", name: "Razer", measured: "2026-12-04")
        let merged = Calibration(microphones: [Self.razer]).merging(Calibration(microphones: [silent]))
        #expect(merged.microphones == [Self.razer])
        let other = Calibration.Microphone.notMeasurable(uid: "Dock", name: "Dock", measured: "2026-12-04")
        #expect(Calibration(microphones: [Self.razer]).merging(Calibration(microphones: [other])).microphones == [Self.razer, other])
    }

    /// The entry says `"measurable": false` and has no delay; one written before has no such key and is measurable (D95).
    @Test func aNotMeasurableMicrophoneRoundTripsAsReadableJSON() throws {
        let silent = Calibration.Microphone.notMeasurable(uid: "Dock", name: "CalDigit Line In", measured: "2026-12-03")
        let calibration = Calibration(microphones: [Self.razer, silent])
        let json = String(decoding: try calibration.jsonData(), as: UTF8.self)
        #expect(json.contains(#""measurable" : false"#))
        #expect(!json.contains(#""measurable" : true"#))
        #expect(try Calibration.read(json: calibration.jsonData()) == .init(calibration: calibration, notes: []))
    }

    @Test func aMeasurableKeyOfTheWrongTypeDropsTheEntryAndAMissingDelayOfAMeasurableOneToo() throws {
        let json = #"""
        {"microphones": [{"uid": "A", "name": "Dock", "measurable": "no", "measured": "d"},
                         {"uid": "B", "name": "Razer", "measured": "d"},
                         {"uid": "C", "name": "Line", "measurable": false, "audioInputDelay": 0.5, "measured": "d"}]}
        """#
        let read = try Calibration.read(json: Data(json.utf8))
        #expect(read.calibration.microphones == [.notMeasurable(uid: "C", name: "Line", measured: "d")])
        #expect(read.notes == [
            "Calibration of Dock dropped: its measurable has the wrong type; calibrate again",
            "Calibration of Razer dropped: its audioInputDelay is missing; calibrate again",
        ])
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
