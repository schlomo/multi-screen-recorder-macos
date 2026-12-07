import Foundation
import Testing
@testable import RecorderLogic

@Suite(.timeLimit(.minutes(3))) struct CalibrationAnalysisTests {
    static let aimed = [2.0, 3.4, 4.9, 6.2, 7.7, 9.0, 10.5, 11.8, 13.3, 14.6]
    /// The rise needed these series are read with: a screen's, the most a camera ever needed before its rise needed
    /// followed its quiet rise. Read with its own (see `FlashSignalTests.oneRegionIsTheWholePicture`), lower, a BRIO
    /// series shows more of its flashes.
    static let needed = CalibrationAnalysis.screenFlashRiseNeeded
    static let rate = 48_000.0

    /// A camera's frames at 30 fps, bright from `delay` after each aimed time for 0.1 s.
    private func cameraSeeing(delay: Double, contrast: Double) -> (times: [Double], lumas: [Double]) {
        let times = (0..<480).map { Double($0) / 30 }
        let lumas = times.map { time in
            Self.aimed.contains { time >= $0 + delay && time < $0 + delay + 0.1 } ? 0.2 + contrast : 0.2
        }
        return (times, lumas)
    }

    /// Faint noise from 0.5 s on, with `sounds` added: each a shape at an offset after every aimed time.
    private func microphoneHearing(_ sounds: [(shape: [Float], offset: Double, level: Float)], noise: Float = 0.005) -> [Float] {
        var generator = SystemRandomNumberGenerator()
        var samples = (0..<Int(16 * Self.rate)).map { _ in Float.random(in: -noise...noise, using: &generator) }
        for time in Self.aimed {
            for sound in sounds {
                let first = Int(((time + sound.offset - 0.5) * Self.rate).rounded())
                for (index, value) in sound.shape.enumerated() { samples[first + index] += sound.level * value }
            }
        }
        return samples
    }

    @Test func aCameraSeeingTheFlashesHasItsPictureDelayWithinAFrameAndAllAgree() throws {
        let (times, lumas) = cameraSeeing(delay: 0.185, contrast: 0.6)
        let flashes = CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: Self.aimed, needed: Self.needed)
        #expect(flashes.count == 10)
        let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(abs(found.delay - 0.185) < 1.0 / 30)
        #expect(found.agreeing == 10)
    }

    /// A camera's frames at 30 fps, `base` brightness, rising by `rise` over `frames` frames from each aimed time + 0.2 s,
    /// back at `base` 3 frames after the top.
    private func cameraRising(rise: Double, over frames: Int, base: Double = 0.4) -> (times: [Double], lumas: [Double]) {
        let times = (0..<480).map { Double($0) / 30 }
        let lumas = times.indices.map { index -> Double in
            let steps = Self.aimed.map { index - Int(($0 * 30).rounded()) - 6 }.filter { $0 >= 0 }.min() ?? 0
            return steps > frames + 3 ? base : base + rise * Double(min(steps, frames)) / Double(frames)
        }
        return (times, lumas)
    }

    /// A Logitech BRIO's picture, recorded live: its flashes rise by about 0.1 over 2 to 3 frames, in a series
    /// ranging 0.267 to 0.604 (the page, the auto-exposure), so no single frame rises by half the range. The rise
    /// just before the flash aimed at 8.228 s is the page moving, not that flash: a camera sees no flash before
    /// the screens show it.
    @Test func aBrioWhoseFlashesRiseOverSeveralFramesIsCalibrated() throws {
        let flashes = CalibrationAnalysis.flashes(times: BrioFlashSeries.times, lumas: BrioFlashSeries.lumas, aimed: BrioFlashSeries.aimed, needed: Self.needed)
        let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: BrioFlashSeries.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        let details = CalibrationAnalysis.flashDetails(times: BrioFlashSeries.times, lumas: BrioFlashSeries.lumas, aimed: BrioFlashSeries.aimed, needed: Self.needed)
        #expect(details.allSatisfy { ($0.found ?? $0.aimed) >= $0.aimed - CalibrationAnalysis.flashEarliest }, "\(details.map(\.text))")
        #expect(found.agreeing == 7, "\(found)")
        #expect(abs(found.delay - 0.054) < 0.001, "\(found)")
    }

    /// A flash is the first rise far enough: the auto-exposure's rebound after it, as large, is the camera reacting.
    /// The flash aimed at 16.103 s rises 0.040 from its baseline but its top is only 0.039 above the frame before the
    /// search window, so it is not taken; the other 9 agree.
    @Test func aBrioWhoseAutoExposureReboundsAfterEachFlashIsTimedAtTheFlash() throws {
        let flashes = CalibrationAnalysis.flashes(
            times: BrioReboundSeries.times, lumas: BrioReboundSeries.lumas, aimed: BrioReboundSeries.aimed, needed: Self.needed)
        let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: BrioReboundSeries.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(found.agreeing == 9, "\(found)")
        #expect(abs(found.delay - 0.063) < 0.001, "\(found)")
    }

    /// The same BRIO with each flash's own rise 30% weaker, its auto-exposure's dip and rebound unchanged: the
    /// rebound only climbs back to where the brightness was before the flash, so it is no flash.
    @Test func aReboundThatOnlyClimbsBackIsNoFlash() {
        var lumas = BrioReboundSeries.lumas
        let times = BrioReboundSeries.times
        for aimed in BrioReboundSeries.aimed {
            let before = lumas[times.lastIndex { $0 <= aimed - CalibrationAnalysis.flashEarliest }!]
            var frame = times.firstIndex { $0 >= aimed - CalibrationAnalysis.flashEarliest }!
            while lumas[frame] <= before { frame += 1 }
            while lumas[frame] > before {
                lumas[frame] = before + 0.7 * (lumas[frame] - before)
                frame += 1
            }
        }
        let flashes = CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: BrioReboundSeries.aimed, needed: Self.needed)
        let found = CalibrationAnalysis.delay(of: flashes, aimed: BrioReboundSeries.aimed, within: CalibrationAnalysis.agreementOfFrameTimes)
        #expect(found.map { !CalibrationAnalysis.accepts($0, within: Calibration.pictureDelays) } ?? true, "\(String(describing: found))")
    }

    @Test func aSlowDriftIsNotAFlash() {
        let (times, lumas) = cameraRising(rise: 0.2, over: 20)
        #expect(CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: Self.aimed, needed: Self.needed).isEmpty)
    }

    /// Halfway up lies between its first and second frame.
    @Test func aRiseOverThreeFramesIsTimedWhereItCrossesHalfwayUp() throws {
        let (times, lumas) = cameraRising(rise: 0.09, over: 3)
        let flashes = CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: Self.aimed, needed: Self.needed)
        #expect(flashes.count == 10)
        let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(abs(found.delay - 0.2 - 1.5 / 30) < 1e-9, "\(found)")
    }

    @Test func aRiseBelowWhatIsNeededIsNotAFlash() {
        let (times, lumas) = cameraRising(rise: 0.03, over: 2)
        #expect(CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: Self.aimed, needed: Self.needed).isEmpty)
    }

    @Test func aCameraNotSeeingTheFlashesHasNone() {
        let (times, lumas) = cameraSeeing(delay: 0.185, contrast: 0.01)
        #expect(CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: Self.aimed, needed: Self.needed).isEmpty)
    }

    @Test func theLargestGroupCountsItsSignals() throws {
        let fiveAgree = Self.aimed.enumerated().map { $0.element + ($0.offset < 5 ? 0.2 : 0.05 * Double($0.offset)) }
        let found = try #require(CalibrationAnalysis.delay(of: fiveAgree, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(found.agreeing == 5)
        #expect(CalibrationAnalysis.delay(of: [], aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes) == nil)
    }

    @Test func outliersDoNotMoveTheDelay() throws {
        let signals = Self.aimed.enumerated().map { $0.element + ($0.offset < 7 ? 0.2 : 0.6 - 0.1 * Double($0.offset - 7)) }
        let found = try #require(CalibrationAnalysis.delay(of: signals, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(abs(found.delay - 0.2) < 1e-9)
        #expect(found.agreeing == 7)
    }

    /// A camera's flashes against the aimed times scatter by up to a frame (on the ticks, the owner's BRIO, 2026-12-03
    /// 19:09: +0, +33 and +67 ms around one delay): delays within one frame either way of the group's center agree.
    @Test func delaysSplitBetweenNeighbouringFramesAgree() throws {
        let offsets = [0.004, 0.034, 0.064, 0.034, 0.004, 0.034, 0.064, 0.034, 0.004, 0.034]
        let signals = zip(Self.aimed, offsets).map { $0 + $1 }
        let found = try #require(CalibrationAnalysis.delay(of: signals, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(found.agreeing == 10, "\(found)")
        #expect(abs(found.delay - 0.034) < 1e-9, "\(found)")
    }

    /// A camera's flashes split 5 and 5 across two neighbouring frames are one delay, their median halfway between.
    @Test func flashesSplitEvenlyAcrossNeighbouringFramesAgree() throws {
        let signals = Self.aimed.enumerated().map { $0.element + ($0.offset < 5 ? 0.1 : 0.1 + 1.0 / 30) }
        let found = try #require(CalibrationAnalysis.delay(of: signals, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(found.agreeing == 10, "\(found)")
        #expect(abs(found.delay - (0.1 + 1.0 / 60)) < 1e-9, "\(found)")
    }

    /// An even group's delay is the mean of its two middle delays (the owner's laptop-only FaceTime, 2026-12-07 13:38:
    /// the upper one put it 5.5 ms late).
    @Test func anEvenGroupsDelayIsItsMedian() throws {
        let offsets = [0.022, 0.046, 0.022, 0.053, 0.031, 0.057, 0.042, 0.026]
        let signals = zip(Self.aimed, offsets).map { $0 + $1 }
        let found = try #require(CalibrationAnalysis.delay(of: signals, aimed: Array(Self.aimed.prefix(8)), spanningAtMost: 0.0417))
        #expect(found.agreeing == 8, "\(found)")
        #expect(abs(found.delay - 0.0365) < 1e-9, "\(found)")
    }

    /// Two frames apart, or one and a half, is no longer the same delay.
    @Test(arguments: [2.1, 1.5])
    func flashesFramesApartDoNotAgree(frames: Double) throws {
        let signals = Self.aimed.enumerated().map { $0.element + ($0.offset < 5 ? 0.1 : 0.1 + frames / 30) }
        let found = try #require(CalibrationAnalysis.delay(of: signals, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(found.agreeing == 5, "\(found)")
    }

    /// Calibration tones found in a microphone's sound are timed to the sample: 30 ms apart is not the same delay.
    @Test func tonesThirtyMillisecondsApartDoNotAgree() throws {
        let offsets = [0.2, 0.23, 0.26, 0.2, 0.23, 0.26, 0.2, 0.23, 0.26, 0.2]
        let signals = zip(Self.aimed, offsets).map { $0 + $1 }
        let found = try #require(CalibrationAnalysis.delay(of: signals, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfSampleTimes))
        #expect(found.agreeing == 4, "\(found)")
        #expect(!CalibrationAnalysis.accepts(found, within: Calibration.audioInputDelays))
    }

    /// A delay longer than the search window pairs each signal with the next aimed time, at scattered delays: no
    /// group has the signals needed.
    @Test func aDelayBeyondTheSearchWindowHasTooFewAgreeing() {
        let signals = Self.aimed.map { $0 + 1.45 }
        let found = CalibrationAnalysis.delay(of: signals, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfFrameTimes)
        #expect((found?.agreeing ?? 0) < CalibrationAnalysis.signalsNeeded)
    }

    @Test(arguments: [
        (CalibrationAnalysis.Agreement(delay: 0.2, agreeing: 6), true),
        (CalibrationAnalysis.Agreement(delay: 0.2, agreeing: 5), false),
        (CalibrationAnalysis.Agreement(delay: -0.02, agreeing: 10), true),
        (CalibrationAnalysis.Agreement(delay: -0.03, agreeing: 10), false),
        (CalibrationAnalysis.Agreement(delay: 0.8, agreeing: 10), true),
        (CalibrationAnalysis.Agreement(delay: 0.81, agreeing: 10), false),
    ])
    func aValueIsKeptWithSixAgreeingWithinItsRange(agreed: CalibrationAnalysis.Agreement, kept: Bool) {
        #expect(CalibrationAnalysis.accepts(agreed, within: Calibration.audioInputDelays) == kept)
    }

    @Test func theToneIsTheSweepAtItsLevelWithSoftEdges() {
        let tone = CalibrationAnalysis.tone(sampleRate: Self.rate)
        #expect(tone.count == 5_760)
        #expect(tone.first == 0)
        #expect(abs(tone.last ?? 1) < 0.001)
        #expect(abs((tone.map(abs).max() ?? 0) - 0.3) < 0.001)
    }

    /// The calibration tone 0.558 s after each aimed time, its echo 20 ms later.
    @Test func aMicrophoneHearingTheCalibrationTonesHasItsAudioInputDelayAndTheEchoIsIgnored() throws {
        let tone = CalibrationAnalysis.tone(sampleRate: Self.rate)
        let samples = microphoneHearing([(tone, 0.558, 1.5), (tone, 0.578, 0.9)])
        let tones = CalibrationAnalysis.tones(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        #expect(tones.count == 10)
        let found = try #require(CalibrationAnalysis.delay(of: tones, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfSampleTimes))
        #expect(abs(found.delay - 0.558) < 0.0005)
        #expect(found.agreeing == 10)
    }

    /// A key press: a loud click, much louder than the calibration tone and before it, is not taken for it.
    @Test func aLouderClickIsNotTakenForTheCalibrationTone() throws {
        let tone = CalibrationAnalysis.tone(sampleRate: Self.rate)
        let click = (0..<240).map { Float($0 % 2 == 0 ? 1 : -1) }
        let samples = microphoneHearing([(tone, 0.3, 0.5), (click, 0.1, 0.9)])
        let tones = CalibrationAnalysis.tones(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        let found = try #require(CalibrationAnalysis.delay(of: tones, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfSampleTimes))
        #expect(abs(found.delay - 0.3) < 0.0005)
        #expect(found.agreeing == 10)
    }

    /// A quiet room: the calibration tone stands far above the noise.
    @Test func aQuietMicrophoneHearingTheCalibrationTonesHasAllAgreeing() throws {
        let tone = CalibrationAnalysis.tone(sampleRate: Self.rate)
        let samples = microphoneHearing([(tone, 0.033, 0.2)], noise: 0.0001)
        let tones = CalibrationAnalysis.tones(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        let found = try #require(CalibrationAnalysis.delay(of: tones, aimed: Self.aimed, within: CalibrationAnalysis.agreementOfSampleTimes))
        #expect(abs(found.delay - 0.033) < 0.0005)
        #expect(found.agreeing == 10)
    }

    @Test func aMicrophoneHearingOnlyNoiseHasNoCalibrationTones() {
        let samples = microphoneHearing([], noise: 0.1)
        #expect(CalibrationAnalysis.tones(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed).isEmpty)
    }

    /// A steady 1 kHz hum is not the sweep.
    @Test func aSteadyToneIsNotTheCalibrationTone() {
        let hum = (0..<5_760).map { Float(0.3 * sin(2 * Double.pi * 1_000 * Double($0) / Self.rate)) }
        let samples = microphoneHearing([(hum, 0.3, 1)])
        #expect(CalibrationAnalysis.tones(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed).isEmpty)
    }

    /// Each flash's time on the screens is the earliest screen file's frame showing it; a flash no screen shows has
    /// none (D94).
    @Test func eachFlashIsShownWhereTheEarliestScreenFileShowsIt() {
        let dell = [2.0333, 2.0667, 3.4333, 4.9333]
        let builtIn = [2.0667, 3.4, 4.9667]
        #expect(CalibrationAnalysis.screenFlashes([dell, builtIn], aimed: [2.0, 3.4, 4.9, 6.2]) == [2.0333, 3.4, 4.9333])
        #expect(CalibrationAnalysis.screenFlashes([], aimed: [2.0]).isEmpty)
    }

    /// A screen file's flash counts up to `screenFlashLatest`, 0.1 s, after its aimed time: the owner's screens showed
    /// them at most 65 ms late; a screen file showing them later (a starved stream) is not the light the camera saw.
    @Test func aScreenFilesFlashCountsUpTo01SecondsAfterItsAimedTime() {
        #expect(CalibrationAnalysis.screenFlashLatest == 0.1)
        #expect(CalibrationAnalysis.screenFlashes([[1.9667, 3.4667, 5.0333]], aimed: [2.0, 3.4, 4.9]) == [1.9667, 3.4667])
    }

    /// The owner's runs: every screen file shows all 10 flashes within the window.
    @Test func theOwnersScreensShowEveryFlashWithinTheWindow() {
        for (screens, aimed) in [
            (RoomFlashSeries.screens, RoomFlashSeries.aimed), (QuietRoomOsmoSeries.screens, QuietRoomOsmoSeries.aimed),
            (FaintRoomSeries.screens, FaintRoomSeries.aimed),
        ] {
            for screen in screens { #expect(CalibrationAnalysis.screenFlashes([screen], aimed: aimed).count == 10) }
        }
    }

    /// How far apart the screen files show the flashes: the median over the flashes of the latest less the earliest
    /// screen file's frame showing each, 0 with one screen. The owner's DELL and Wacom at 21:25 (the Wacom a frame later
    /// at 5 of 10) are half a frame apart, below `oneFrameAtMost`; two screens 2 frames apart are not.
    @Test func theScreenFilesShowTheFlashesThisFarApart() {
        let frame = CalibrationAnalysis.frameDuration
        #expect(CalibrationAnalysis.screensApart([FaintRoomSeries.screens[0]], aimed: FaintRoomSeries.aimed) == 0)
        let owners = CalibrationAnalysis.screensApart(FaintRoomSeries.screens, aimed: FaintRoomSeries.aimed)
        #expect(abs(owners - frame / 2) < 0.001, "\(owners)")
        #expect(owners <= CalibrationAnalysis.oneFrameAtMost * frame)
        let apart = CalibrationAnalysis.screensApart([FaintRoomSeries.screens[0], FaintRoomSeries.screens[0].map { $0 + 2 * frame }], aimed: FaintRoomSeries.aimed)
        #expect(abs(apart - 2 * frame) < 0.001, "\(apart)")
    }

    @Test func aSeenFlashHasItsTimeAndItsBrightnessRise() throws {
        let (times, lumas) = cameraSeeing(delay: 0.185, contrast: 0.6)
        let details = CalibrationAnalysis.flashDetails(times: times, lumas: lumas, aimed: Self.aimed, needed: Self.needed)
        #expect(details.count == 10)
        let first = try #require(details.first)
        #expect(first.kind == .flash && first.aimed == 2.0)
        #expect(abs((first.found ?? 0) - 2.185) < 1.0 / 30)
        #expect(abs(first.measure - 0.6) < 1e-9)
        #expect(first.text == "flash at 2.000 s: found at 2.200 s (+0.200 s), halfway up at 2.183 s (+0.183 s), brightness rise 0.60 from 0.20 to 0.80 in 1 frame")
    }

    @Test func aFlashNotSeenHasNoTimeButTheLargestRiseInItsWindow() throws {
        let (times, lumas) = cameraSeeing(delay: 0.185, contrast: 0.01)
        let first = try #require(CalibrationAnalysis.flashDetails(times: times, lumas: lumas, aimed: Self.aimed, needed: Self.needed).first)
        #expect(first.found == nil)
        #expect(abs(first.measure - 0.01) < 1e-9)
        #expect(first.text == "flash at 2.000 s: not found, brightness rise 0.01 from 0.20 to 0.21 in 1 frame, 0.040 needed", "\(first.text)")
    }

    @Test func aRiseThatOnlyClimbsBackSaysItsTopIsTooLow() throws {
        let times = (0..<90).map { Double($0) / 30 }
        let lumas = times.map { $0 >= 2.1 && $0 < 2.2 ? 0.2 : 0.3 }
        let first = try #require(CalibrationAnalysis.flashDetails(times: times, lumas: lumas, aimed: [2.0], needed: Self.needed).first)
        #expect(first.found == nil)
        #expect(first.text == "flash at 2.000 s: not found, brightness rise 0.10 from 0.20 to 0.30 in 1 frame, a top 0.040 above 0.30 needed", "\(first.text)")
    }

    @Test func aToneHeardHasItsTimeAndMatchAndOneNotHeardHasItsBestMatch() throws {
        let tone = CalibrationAnalysis.tone(sampleRate: Self.rate)
        let heard = CalibrationAnalysis.toneDetails(
            samples: microphoneHearing([(tone, 0.558, 1.5)]), start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        #expect(heard.count == 10)
        let first = try #require(heard.first)
        #expect(first.kind == .tone && abs((first.found ?? 0) - 2.558) < 0.0005 && first.measure > 0.5)
        #expect(first.text.hasPrefix("tone at 2.000 s: found at 2.558 s (+0.558 s), match "))
        let silent = CalibrationAnalysis.toneDetails(
            samples: microphoneHearing([], noise: 0.1), start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        #expect(silent.allSatisfy { $0.found == nil && $0.measure < Double(CalibrationAnalysis.toneMatchNeeded) })
        #expect(silent[0].text.hasPrefix("tone at 2.000 s: not found, match 0."))
    }

    @Test func tonesAreTheFoundTimesOfTheDetails() {
        let tone = CalibrationAnalysis.tone(sampleRate: Self.rate)
        let samples = microphoneHearing([(tone, 0.558, 1.5)])
        let details = CalibrationAnalysis.toneDetails(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        #expect(CalibrationAnalysis.tones(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed) == details.compactMap(\.found))
    }

    /// A sound read from a later sample on, as a calibration run reads it from the countdown on, finds the same.
    @Test func aSoundReadFromALaterSampleFindsTheSame() {
        let tone = CalibrationAnalysis.tone(sampleRate: Self.rate)
        let samples = microphoneHearing([(tone, 0.558, 1.5)], noise: 0.01)
        let whole = CalibrationAnalysis.toneDetails(samples: samples, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        let firstSample = Int(Self.rate) + 7
        let later = CalibrationAnalysis.toneDetails(
            samples: Array(samples[firstSample...]), firstSample: firstSample, start: 0.5, sampleRate: Self.rate, aimed: Self.aimed)
        #expect(later == whole)
    }

    @Test func eachFrameTimeReadIsItsFramesCaptureTime() {
        let frame = CalibrationAnalysis.frameDuration
        let captured = [10.001, 10.040, 10.040, 10.105]
        #expect(CalibrationAnalysis.captureTimes(of: [frame, 3 * frame + 0.0004], frameCaptureTimes: captured) == [10.040, 10.105])
        #expect(CalibrationAnalysis.captureTimes(of: [0, 4 * frame], frameCaptureTimes: captured) == nil, "a frame beyond them")
    }

    /// A camera's frame that caught part of a flash lies part of the way up: the crossing is placed in proportion between
    /// it and the frame before; frames further apart than `halfwayGapAtMost` (a frame dropped) are not interpolated.
    @Test func aFlashIsTimedWhereItCrossesHalfwayUpBetweenTwoFrames() {
        let frame = CalibrationAnalysis.frameDuration
        let times = [1.0, 1.0 + frame, 1.0 + 2 * frame]
        #expect(abs(CalibrationAnalysis.halfwayCrossing(times: times, lumas: [0.2, 0.6, 1.0], at: 1, level: 0.6) - times[1]) < 1e-12)
        #expect(abs(CalibrationAnalysis.halfwayCrossing(times: times, lumas: [0.2, 0.3, 1.0], at: 2, level: 0.6) - (times[1] + 3.0 / 7 * frame)) < 1e-12)
        let dropped = [1.0, 1.0 + frame, 1.0 + 2 * frame, 1.0 + 4 * frame]
        #expect(CalibrationAnalysis.halfwayCrossing(times: dropped, lumas: [0.2, 0.2, 0.2, 1.0], at: 3, level: 0.6) == dropped[3])
        #expect(CalibrationAnalysis.halfwayCrossing(times: times, lumas: [0.2, 1.0, 1.0], at: 0, level: 0.6) == times[0])
    }

    /// The median gap of an even number is the mean of its two middle gaps (30, 40, 50 and 60 ms: 45 ms).
    @Test func theGapLimitOfAnEvenNumberOfGapsIsFromTheMeanOfTheMiddleTwo() {
        let times = [0.0, 0.03, 0.07, 0.12, 0.18]
        #expect(abs(CalibrationAnalysis.halfwayGapAtMost(times: times) - 1.5 * 0.045) < 1e-12)
    }

    /// The gap limit is relative to the camera's own frame interval: a 15 fps camera's flash is interpolated too, and
    /// a frame it dropped (a gap of two of its intervals) is not.
    @Test func aSlowCamerasFlashIsInterpolatedAndItsDroppedFrameIsNot() {
        let interval = 1.0 / 15
        let times = (0..<6).map { 1.0 + Double($0) * interval }
        let lumas = [0.2, 0.2, 0.2, 0.3, 1.0, 1.0]
        #expect(abs(CalibrationAnalysis.halfwayGapAtMost(times: times) - 1.5 * interval) < 1e-12)
        #expect(abs(CalibrationAnalysis.halfwayCrossing(times: times, lumas: lumas, at: 4, level: 0.6) - (times[3] + 3.0 / 7 * interval)) < 1e-12)
        let dropped = Array(times[0...3]) + [times[5]]
        #expect(CalibrationAnalysis.halfwayCrossing(times: dropped, lumas: [0.2, 0.2, 0.2, 0.3, 1.0], at: 4, level: 0.6) == dropped[4])
    }

    /// The half frame in a saved picture delay: a camera slower than the ticks, all of whose frames a recording keeps,
    /// by its capture times, whatever its format says (set to 25 by ranges leaving out 30, slowed to 15 in dim light);
    /// one at the ticks' rate or faster, of which a recording keeps only the frames on its ticks, by its format's rate.
    @Test func theSavedPictureDelayAddsHalfTheCamerasOwnFrameInterval() {
        func format(_ rates: ClosedRange<Double>) -> CameraFormat {
            CameraFormat(size: FrameSize(width: 1920, height: 1080), maxFramesPerSecond: rates.upperBound, minFramesPerSecond: rates.lowerBound)
        }
        /// The capture times a recording keeps of a camera delivering `rate` frames a second: each tick's newest frame.
        func kept(_ rate: Double) -> [Double] { (0..<60).map { tick in (Double(tick) / 30 * rate).rounded(.down) / rate } }
        func interval(_ rate: Double, _ rates: ClosedRange<Double>) -> Double {
            CalibrationAnalysis.cameraFrameInterval(times: kept(rate), format: format(rates))
        }
        #expect(abs(interval(25, 15...60) - 1.0 / 25) < 1e-9, "set to 25 by ranges 15 to 25 and 50 to 60")
        #expect(abs(interval(15, 5...30) - 1.0 / 15) < 1e-9, "slowed in dim light")
        #expect(abs(interval(30, 5...30) - 1.0 / 30) < 1e-9)
        #expect(abs(interval(60, 60...60) - 1.0 / 60) < 1e-9, "its file keeps every other frame")
        #expect(abs(interval(50, 50...60) - 1.0 / 50) < 1e-9)
        #expect(CalibrationAnalysis.pictureDelay(halfwayDelay: 0.1, frameInterval: 1.0 / 25) == 0.1 + 0.02)
    }

    @Test func aSlowCamerasRepeatedFramesDoNotNarrowItsGapLimit() {
        let interval = 1.0 / 15
        let times = (0..<12).map { 1.0 + Double($0 / 2) * interval }
        #expect(abs(CalibrationAnalysis.halfwayGapAtMost(times: times) - 1.5 * interval) < 1e-12)
    }
}
