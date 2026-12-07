import Testing
@testable import RecorderLogic

/// A calibration run's result (D94): a row per recorded camera, audio input and the system audio, its delay when kept,
/// how many signals agreed and what came of it.
@Suite struct CalibrationResultRowTests {
    private let osmo = SourceCell.camera(1, name: "OsmoPocket4P")
    private let osmoMicrophone = SourceCell.audioInput(2, name: "OsmoPocket4P")
    private let system = SourceCell.systemAudio(isRecorded: true)

    private func camera(_ delay: Double, agreeing: Int) -> CalibrationResultRow {
        CalibrationResultRow(source: osmo, agreement: .init(delay: delay, agreeing: agreeing), signals: 10, range: Calibration.pictureDelays)
    }

    private func microphone(_ agreement: CalibrationAnalysis.Agreement?) -> CalibrationResultRow {
        CalibrationResultRow(source: osmoMicrophone, agreement: agreement, signals: 10, range: Calibration.audioInputDelays)
    }

    private func systemAudio(_ agreement: CalibrationAnalysis.Agreement?) -> CalibrationResultRow {
        CalibrationResultRow(source: system, agreement: agreement, signals: 10, range: Calibration.systemAudioDelays)
    }

    @Test func aCameraIsCalibratedOrToldWhyNot() {
        #expect(camera(0.1884, agreeing: 10).cells == ["Camera 1 - OsmoPocket4P", "188 ms", "10 of 10", "calibrated"])
        #expect(camera(0.1884, agreeing: 10).keptDelay == 0.1884)
        #expect(camera(0.2, agreeing: 3).cells == ["Camera 1 - OsmoPocket4P", "–", "3 of 10", "saw too few flashes at one delay: hold a white sheet of paper in front of it and calibrate again"])
        #expect(camera(0.2, agreeing: 3).keptDelay == nil)
        #expect(camera(0.609, agreeing: 8).cells == ["Camera 1 - OsmoPocket4P", "–", "8 of 10", "not plausible (609 ms): calibrate again"])
        let none = CalibrationResultRow(source: osmo, agreement: nil, signals: 10, range: Calibration.pictureDelays)
        #expect(none.cells == [
            "Camera 1 - OsmoPocket4P", "–", "0 of 10",
            "saw no flash: turn it so it sees a screen, or hold a white sheet of paper in front of it",
        ])
        let calibratedAgreement = CalibrationAnalysis.Agreement(delay: 0.19, agreeing: 10)
        let twoDelays = CalibrationResultRow(source: osmo, refusal: .flashesAtTwoDelays, agreement: calibratedAgreement, signals: 10)
        #expect(twoDelays.cells == [
            "Camera 1 - OsmoPocket4P", "–", "10 of 10",
            "saw the flashes at two delays: keep still, keep a second screen out of view and calibrate again",
        ])
        #expect(twoDelays.keptDelay == nil)
        let uneven = CalibrationResultRow(source: osmo, refusal: .flashesUneven, agreement: .init(delay: 0.19, agreeing: 7), signals: 10)
        #expect(uneven.cells == [
            "Camera 1 - OsmoPocket4P", "–", "7 of 10",
            "saw the flashes unevenly: keep still and calibrate again",
        ])
        #expect(uneven.keptDelay == nil)
        var slowUneven = uneven
        slowUneven.slowFramesPerSecond = 7.5
        #expect(slowUneven.resultText == "saw the flashes unevenly: keep still and calibrate again; at 7.5 frames per second it may not calibrate")
        var slowTooFew = camera(0.2, agreeing: 3)
        slowTooFew.slowFramesPerSecond = 15
        #expect(slowTooFew.resultText.hasSuffix("calibrate again; at 15 frames per second it may not calibrate"))
        var slowAtAFormatsRate = uneven
        slowAtAFormatsRate.slowFramesPerSecond = 24.0004
        #expect(slowAtAFormatsRate.resultText.hasSuffix("; at 24 frames per second it may not calibrate"))
        var slowCalibrated = camera(0.1884, agreeing: 10)
        slowCalibrated.slowFramesPerSecond = 15
        #expect(slowCalibrated.resultText == "calibrated")
        let noFlash = CalibrationResultRow(source: osmo, refusal: .noSignal, agreement: calibratedAgreement, signals: 10)
        #expect(noFlash.result == .noSignal)
        #expect(noFlash.keptDelay == nil)
        var fewScreenFlashes = CalibrationResultRow(source: osmo, result: .tooFewScreenFlashes)
        fewScreenFlashes.slowFramesPerSecond = 15
        #expect(fewScreenFlashes.cells == ["Camera 1 - OsmoPocket4P", "–", "–", "the screen files show too few flashes: calibrate again"])
        var screensApart = CalibrationResultRow(source: osmo, result: .screensApart)
        screensApart.slowFramesPerSecond = 15
        #expect(screensApart.cells == ["Camera 1 - OsmoPocket4P", "–", "–", "the screens flashed too far apart: calibrate again"])
        let unread = CalibrationResultRow(source: osmo, result: .noPictureRecorded)
        #expect(unread.cells == ["Camera 1 - OsmoPocket4P", "–", "–", "no picture recorded: calibrate again"])
    }

    @Test func aMicrophoneIsCalibratedOrToldWhyNot() {
        #expect(microphone(.init(delay: -0.012, agreeing: 9)).cells == ["Audio 2 - OsmoPocket4P", "-12 ms", "9 of 10", "calibrated"])
        #expect(microphone(.init(delay: 0.5, agreeing: 5)).result == .disagree)
        #expect(microphone(.init(delay: 0.5, agreeing: 5)).resultText == "the calibration tones disagree: calibrate again")
        #expect(microphone(.init(delay: 0.81, agreeing: 10)).resultText == "not plausible (810 ms): calibrate again")
        #expect(microphone(nil).resultText == "heard no calibration tone: is it on and can it hear the speaker?")
        let noTone = CalibrationResultRow(source: osmoMicrophone, result: .noTonePlayed)
        #expect(noTone.cells == [
            "Audio 2 - OsmoPocket4P", "–", "–", "no calibration tone played: the sound output is not built in or wired",
        ])
    }

    @Test func theSystemAudioIsInSyncWithTheScreensOrCalibratedOrToldWhyNot() {
        #expect(systemAudio(.init(delay: 1.0 / 30, agreeing: 10)).cells == ["Audio 0 - System", "33 ms", "10 of 10", "in sync with the screens"])
        #expect(systemAudio(.init(delay: -0.034, agreeing: 10)).resultText == "calibrated")
        #expect(systemAudio(.init(delay: -0.034, agreeing: 10)).keptDelay == -0.034)
        #expect(systemAudio(nil).resultText == "heard no calibration tone")
        #expect(systemAudio(.init(delay: 0, agreeing: 4)).resultText == "the calibration tones disagree: calibrate again")
        #expect(systemAudio(.init(delay: 0.201, agreeing: 10)).resultText == "not plausible (201 ms): calibrate again")
        #expect(CalibrationResultRow(source: system, result: .noScreenRecorded).cells == [
            "Audio 0 - System", "–", "–", "no screen recorded to compare with",
        ])
        #expect(CalibrationResultRow(source: osmoMicrophone, result: .noSoundRecorded).cells == [
            "Audio 2 - OsmoPocket4P", "–", "–", "no sound recorded: calibrate again",
        ])
        #expect(CalibrationResultRow(source: osmoMicrophone, result: .noSoundCame).cells == [
            "Audio 2 - OsmoPocket4P", "–", "–", "no sound came: is it on?",
        ])
        #expect(CalibrationResultRow(source: system, result: .noSoundCame).cells == [
            "Audio 0 - System", "–", "–", "no sound came: calibrate again",
        ])
        #expect(CalibrationResultRow(source: system, result: .screenFileUnreadable).cells == [
            "Audio 0 - System", "–", "–", "a screen file could not be read: calibrate again",
        ])
        #expect(CalibrationResultRow(source: system, result: .tooFewScreenFlashes).cells == [
            "Audio 0 - System", "–", "–", "the screen files show too few flashes: calibrate again",
        ])
    }

    @Test func theTerminalShowsTheRowsInAlignedColumns() {
        let rows = [camera(0.1884, agreeing: 10), systemAudio(.init(delay: 0.004, agreeing: 10)), microphone(nil)]
        #expect(CalibrationResultRow.text(rows) == """
            Source                   Delay   Agree     Result
            ───────────────────────────────────────────────────────────────────────────────────────────────────────────
            Camera 1 - OsmoPocket4P  188 ms  10 of 10  calibrated
            Audio 0 - System         4 ms    10 of 10  in sync with the screens
            Audio 2 - OsmoPocket4P   –       0 of 10   heard no calibration tone: is it on and can it hear the speaker?

            """)
    }
}
