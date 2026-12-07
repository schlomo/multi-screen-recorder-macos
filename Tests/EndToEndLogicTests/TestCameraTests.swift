import Foundation
import Testing
@testable import EndToEndLogic

@Suite struct TestCameraTests {
    @Test func theModelCarriesTheProtocolNumber() {
        #expect(TestCameraProtocol.version(ofModel: TestCameraProtocol.model) == TestCameraProtocol.version)
        #expect(TestCameraProtocol.version(ofModel: "MSR Test Camera protocol 1") == 1)
        #expect(TestCameraProtocol.version(ofModel: "FaceTime HD Camera") == nil)
        let ids = [TestCameraProtocol.camera, TestCameraProtocol.virtualCamera, TestCameraProtocol.feed].map(\.uniqueID)
        #expect(Set(ids).count == 3)
        #expect(TestCameraProtocol.camera.isUSB && !TestCameraProtocol.virtualCamera.isUSB && !TestCameraProtocol.feed.isUSB)
    }

    @Test func aVanishRequestReadsBackWhatItSays() {
        let request = VanishRequest(milliseconds: 3000, reappearsHeld: .portrait)
        #expect(request.text == "3000 portrait")
        #expect(VanishRequest(request.text) == request)
        for bad in ["", "3000", "-1 portrait", "3000 sideways", "1234567 landscape", "3000 portrait extra"] {
            #expect(VanishRequest(bad) == nil)
        }
    }

    @Test func aPortraitCameraSeesTheMiddleOfTheScreenBoxedInALandscapeFrame() {
        let capture = ScreenSize(width: 640, height: 360)
        #expect(CameraPicture.crop(holding: .landscape, capture: capture) == PixelRect(x: 0, y: 0, width: 640, height: 360))
        #expect(CameraPicture.crop(holding: .portrait, capture: capture) == PixelRect(x: 220, y: 0, width: 202, height: 360))
        #expect(CameraPicture.place(holding: .landscape, frame: TestCameraProtocol.landscape) == PixelRect(x: 0, y: 0, width: 1280, height: 720))
        #expect(CameraPicture.place(holding: .portrait, frame: TestCameraProtocol.landscape) == PixelRect(x: 437, y: 0, width: 406, height: 720))
        #expect(CameraPicture.place(holding: .landscape, frame: TestCameraProtocol.portrait) == PixelRect(x: 0, y: 437, width: 720, height: 406))
        #expect(CameraPicture.place(holding: .portrait, frame: TestCameraProtocol.portrait) == PixelRect(x: 0, y: 0, width: 720, height: 1280))
    }

    @Test func drawingScalesToTheNearestSample() {
        var source: [UInt8] = [1, 2, 3, 4]
        var target = [UInt8](repeating: 0, count: 16)
        source.withUnsafeMutableBufferPointer { from in
            target.withUnsafeMutableBufferPointer { to in
                let plane = Plane(base: to.baseAddress!, width: 4, height: 4, rowBytes: 4)
                plane.draw(Plane(base: from.baseAddress!, width: 2, height: 2, rowBytes: 2),
                           crop: PixelRect(x: 0, y: 0, width: 2, height: 2), into: PixelRect(x: 0, y: 0, width: 4, height: 4))
            }
        }
        #expect(target == [1, 1, 2, 2, 1, 1, 2, 2, 3, 3, 4, 4, 3, 3, 4, 4])
    }

    @Test func theFrameCounterReadsBackWhatWasStamped() {
        let place = CameraPicture.place(holding: .landscape, frame: TestCameraProtocol.landscape)
        var luma = [UInt8](repeating: 100, count: 1280 * 720)
        luma.withUnsafeMutableBufferPointer { pointer in
            FrameCounter.stamp(0xA5C3, into: Plane(base: pointer.baseAddress!, width: 1280, height: 720, rowBytes: 1280), place: place)
        }
        let strip = FrameCounter.strip(in: place)
        let blocks = (0..<FrameCounter.bits).map { luma[strip.y * 1280 + strip.x + $0 * FrameCounter.block + FrameCounter.block / 2] }
        #expect(FrameCounter.read(blocks) == 0xA5C3)
        #expect(FrameCounter.read([16, 235]) == nil)
    }

    @Test func theFrameCounterNamesARepeatAndAGap() {
        #expect(FrameCounter.failures([5, 6, 7, 8], file: "f").isEmpty)
        #expect(FrameCounter.failures([65535, 0, 1], file: "f").isEmpty)
        #expect(FrameCounter.failures([103, 104, 104, 107, nil], file: "f") == [
            "f: frame 2 shows feed frame 104 after 104, a repeat",
            "f: frame 3 shows feed frame 107 after 104, a gap of 2",
            "f: frame 4 has no readable counter",
        ])
    }

    /// A feed frame the feed never sent leaves the recorder nothing but the frame before, then the next: the rig's
    /// repeat and gap, a detail line and no failure (the run of 2026-12-04: "frame 73 shows feed frame 167 after 167",
    /// "frame 74 shows feed frame 169 after 167" with feed frame 168 not sent).
    @Test func theFrameCounterTellsTheFeedsGapFromTheRecorders() {
        let found = FrameCounter.check([165, 166, 167, 167, 169, 170], file: "f", unsent: [168])
        #expect(found.failures.isEmpty)
        #expect(found.rig == [
            "f: frame 3 shows feed frame 167 after 167, a repeat: the rig's: the feed did not send feed frame 168",
            "f: frame 4 shows feed frame 169 after 167, a gap of 1: the rig's: the feed did not send feed frame 168",
        ])
        #expect(FrameCounter.failures([165, 166, 167, 167, 169, 170], file: "f", unsent: [168]).isEmpty)
        #expect(FrameCounter.failures([65534, 65535, 65535, 1], file: "f", unsent: [65536]).isEmpty)
    }

    /// Anything the unsent feed frames do not explain still fails: a repeat where the next frame was sent, a gap larger
    /// than the unsent run, a gap at other frames, an unreadable counter.
    @Test func theFrameCounterStillFailsWhatTheFeedsGapDoesNotExplain() {
        // Feed frame 191 unsent explains the repeat and the gap at frames 2 and 3; the repeat of 193 has 194 sent.
        #expect(FrameCounter.failures([189, 190, 190, 192, 193, 193], file: "f", unsent: [191, 65536 + 3]) == [
            "f: frame 5 shows feed frame 193 after 193, a repeat",
        ])
        #expect(FrameCounter.failures([166, 167, 170], file: "f", unsent: [168]) == ["f: frame 2 shows feed frame 170 after 167, a gap of 2"])
        #expect(FrameCounter.failures([166, 167, 169], file: "f", unsent: [200]) == ["f: frame 2 shows feed frame 169 after 167, a gap of 1"])
        #expect(FrameCounter.failures([166, nil], file: "f", unsent: [167]) == ["f: frame 1 has no readable counter"])
        // Only the first repeat is the one unsent frame's: the second and third wait for feed frames 169 and 170.
        #expect(FrameCounter.failures([166, 167, 167, 167, 167, 169], file: "f", unsent: [168]) == [
            "f: frame 3 shows feed frame 167 after 167, a repeat",
            "f: frame 4 shows feed frame 167 after 167, a repeat",
        ])
        #expect(FrameCounter.failures([166, 167, 167, 167, 170], file: "f", unsent: [168, 169]) == [])
        // The file shows a frame the feed's record says it never sent: contradicted, whatever came before.
        #expect(FrameCounter.failures([166, 167, 167, 167, 169], file: "f", unsent: [168, 169]) == [
            "f: frame 4 shows feed frame 169, which the feed's record says it did not send"])
        // The file shows the very frame the feed's record says it did not send: the record is contradicted.
        #expect(FrameCounter.failures([166, 167, 167, 168], file: "f", unsent: [168]) == [
            "f: frame 3 shows feed frame 168, which the feed's record says it did not send"])
    }

    /// A record too thin to judge on: more than `EndToEndValues.maxUnsentFeedFrameShare` of the feed frame numbers
    /// spanned unsent (those it skipped when it fell behind too) fails the scenario: the share excused is the share bounded.
    @Test func aFeedThatLeftTooManyFramesUnsentIsTooFewSent() {
        #expect(FrameCounter.tooFewSent(unsent: 2, of: 377) == nil)
        #expect(FrameCounter.tooFewSent(unsent: 7, of: 377) == nil)
        // Three falls behind of 3 frames, the 9 of 377 that passed when only the frames sent were counted.
        #expect(FrameCounter.tooFewSent(unsent: 9, of: 377)?.hasPrefix("too few frames sent: 9 of 377 feed frames unsent") == true)
        let limit = Int(Double(1000) * EndToEndValues.maxUnsentFeedFrameShare)
        #expect(FrameCounter.tooFewSent(unsent: limit, of: 1000) == nil)
        #expect(FrameCounter.tooFewSent(unsent: limit + 1, of: 1000) != nil)
        #expect(FrameCounter.tooFewSent(unsent: 0, of: 0) != nil)
    }

    @Test func theSameSeedDrawsTheSameAndEachStreamItsOwn() {
        var first = SeededDraws(seed: 42, stream: "camera"), again = SeededDraws(seed: 42, stream: "camera")
        var other = SeededDraws(seed: 42, stream: "camera-stall")
        let drawn = (0..<5).map { _ in first.rounded(in: EndToEndValues.feedDelays) }
        #expect(drawn == (0..<5).map { _ in again.rounded(in: EndToEndValues.feedDelays) })
        #expect(drawn != (0..<5).map { _ in other.rounded(in: EndToEndValues.feedDelays) })
        #expect(drawn.allSatisfy { EndToEndValues.feedDelays.contains($0) && ($0 * 1000).rounded() == $0 * 1000 })
        // SplitMix64's published first output for the seed 0, so every Mac draws the same.
        var zero = SeededDraws(seed: 0)
        #expect(zero.next() == 0xE220_A839_7B1D_CDAF)
    }

    /// The recording after calibration lines up only what a delay moves by more than the tolerance: with a picture
    /// delay of one frame (seed 11, 2026-12-04) a delay not applied in the camera file still lined up.
    @Test func theRecordedRunsDelaysAreLargeEnoughThatOneNotAppliedShows() {
        #expect(EndToEndValues.recordedFeedDelays.lowerBound > 2 * EndToEndValues.cameraCalibrationTolerance)
        #expect(EndToEndValues.recordedRelayDelays.lowerBound > 2 * EndToEndValues.microphoneCalibrationTolerance)
        #expect(EndToEndValues.feedDelays.contains(EndToEndValues.recordedFeedDelays.lowerBound))
        #expect(EndToEndValues.relayDelays.contains(EndToEndValues.recordedRelayDelays.lowerBound))
    }

    /// The relay copies nothing at a delay below its own latency: runs drawn at 21, 25 and 30 ms copied no sound while
    /// the recorder's system audio heard every tone, the lowest that copied sound was 44 ms (2026-12-06).
    @Test func theRelaysDelaysLieAboveItsOwnLatency() {
        #expect(EndToEndValues.relayDelays.lowerBound >= 0.080)
    }

    @Test func aFeedFrameShowsTheNewestCaptureAtOrBeforeItsTimeLessTheDelay() {
        let captured = [1.0, 1.033, 1.066]
        #expect(FeedFrameSchedule.shown(at: 0.99, captured: captured) == nil)
        #expect(FeedFrameSchedule.shown(at: 1.033, captured: captured) == 1)
        #expect(FeedFrameSchedule.shown(at: 1.5, captured: captured) == 2)
    }

    @Test func aFlashIsARiseOfTheCapturesBrightness() {
        var trail = FlashTrail()
        trail.add(time: 1, meanBrightness: 0.1)
        trail.add(time: 1.1, meanBrightness: 0.2)
        trail.add(time: 1.2, meanBrightness: 0.9)
        trail.add(time: 1.3, meanBrightness: 0.1)
        #expect(trail.onsets == [1.2])
        #expect(trail.sinceFlash(at: 1.1) == nil)
        #expect(abs(trail.sinceFlash(at: 1.5)! - 0.3) < 1e-9)
    }

    @Test func eachSceneEffectChangesThePictureOnlyAsItSays() {
        let place = PixelRect(x: 0, y: 0, width: 1280, height: 720)
        let reaction = SceneEffect(kind: .reaction, strength: 0.5, seconds: 0.15)
        #expect(reaction.block(in: place, at: 5, sinceFlash: 0.1) == nil)
        #expect(reaction.block(in: place, at: 5, sinceFlash: 0.2) != nil)
        #expect(reaction.tone(at: 5, sinceFlash: 0.2) == (1, 0))
        let dip = SceneEffect(kind: .exposureDip, strength: 0.4, seconds: 0.2)
        #expect(dip.tone(at: 5, sinceFlash: 0.1).gain < 1)
        #expect(dip.tone(at: 5, sinceFlash: 0.3).gain > 1)
        #expect(dip.tone(at: 5, sinceFlash: 0.5) == (1, 0))
        #expect(SceneEffect(kind: .dark, strength: 0.5, seconds: 0).tone(at: 0, sinceFlash: nil) == (0.5, 0))
        let flicker = SceneEffect(kind: .flicker, strength: 0.1, seconds: 1)
        #expect(flicker.tone(at: 2, sinceFlash: nil) == flicker.tone(at: 2, sinceFlash: nil))
        #expect(SceneEffect(kind: .laggingPicture, strength: 0.3, seconds: 0.2).secondPicture! == (0.2, 0.3))
        #expect(SceneEffect.apply((2, 0), to: 200) == CameraPicture.white)
        #expect(SceneEffect.apply((0, 0), to: 200) == CameraPicture.black)
        var draws = SeededDraws(seed: 7)
        for kind in SceneEffect.Kind.allCases {
            let effect = SceneEffect.draw(kind, using: &draws)
            #expect(EndToEndValues.sceneEffects[kind]!.strength.contains(effect.strength))
        }
    }

    @Test func theAudioRelayLinePlaysWhatTheTapHeardTheDelayBeforeByTheirTimeStamps() {
        // 10 samples a second: a sample heard at 1.0 s plays at 1.3 s, whatever block it comes in.
        var line = AudioRelayLine(delay: 0.3, sampleRate: 10, gain: 0.5, noise: 0, seed: 1, longestBlock: 4)
        var output = [Float](repeating: 9, count: 4)
        line.read(&output, frames: 4, at: 1.3)
        #expect(output == [0, 0, 0, 0], "nothing heard yet")
        line.write([1, 2, 3, 4], frames: 4, at: 1.0)
        line.write([5, 6, 7, 8], frames: 4, at: 1.4)
        line.read(&output, frames: 4, at: 1.3)
        #expect(output == [0.5, 1, 1.5, 2])
        line.read(&output, frames: 4, at: 1.9)
        #expect(output == [3.5, 4, 0, 0], "heard from 1.6 s on, nothing heard after 1.7 s yet")
        line.read(&output, frames: 4, at: 1.1)
        #expect(output == [0, 0, 0.5, 1], "silence before the first sample")
        var noisy = AudioRelayLine(delay: 0, sampleRate: 48_000, gain: 0, noise: 0.1, seed: 9)
        var heard = [Float](repeating: 0, count: 1000)
        noisy.read(&heard, frames: 1000, at: 5)
        #expect(heard.allSatisfy { abs($0) <= 0.1 } && heard.contains { abs($0) > 0.05 })
    }

    /// A block whose time stamp is not where the one before ended (a cycle lost or re-timed under load) can move the
    /// relay's delay: the line counts such slips on either side, and the largest, so a run is not judged on them.
    @Test func theAudioRelayLineCountsTheSlipsOfItsTimeStamps() {
        var line = AudioRelayLine(delay: 0.3, sampleRate: 10, gain: 1, noise: 0, seed: 1, longestBlock: 4)
        var output = [Float](repeating: 0, count: 4)
        line.write([1, 2, 3, 4], frames: 4, at: 1.0)
        line.write([1, 2, 3, 4], frames: 4, at: 1.4)
        line.read(&output, frames: 4, at: 2.0)
        line.read(&output, frames: 4, at: 2.4)
        #expect(line.slips == 0)
        line.write([1, 2, 3, 4], frames: 4, at: 1.8 + 0.023)
        line.read(&output, frames: 4, at: 2.8 - 0.01)
        #expect(line.slips == 2)
        #expect(abs(line.largestSlip - 0.023) < 1e-9)
    }

    /// The recording's own slips are counted from the reset: the slips of the marks before it do not count.
    @Test func theAudioRelayLineCountsSlipsFromItsReset() {
        var line = AudioRelayLine(delay: 0.3, sampleRate: 10, gain: 1, noise: 0, seed: 1, longestBlock: 4)
        line.write([1, 2, 3, 4], frames: 4, at: 1.0)
        line.write([1, 2, 3, 4], frames: 4, at: 1.4 + 0.023)
        #expect(line.slips == 1)
        line.resetSlips()
        #expect(line.slips == 0 && line.largestSlip == 0)
        line.write([1, 2, 3, 4], frames: 4, at: 1.823)
        #expect(line.slips == 0)
    }

    /// A slip beyond half a frame can move the loopback device's sound against its own time stamps, the relay's
    /// copies with it (seed 11, 2026-12-04: slips up to 32.0 ms, the audio input delay saved 32.0 ms short of the
    /// truth by the stamps): it is the rig's evidence that a shifted tone is the rig's (`rigMoved`); a smaller slip is
    /// none. Alone it no longer leaves the microphone unjudged (2026-12-06).
    @Test func aRelaySlipBeyondHalfAFrameIsTheRigsEvidence() {
        #expect(AudioShift.slipTooLarge(0.032))
        #expect(!AudioShift.slipTooLarge(0.0122))
        #expect(!AudioShift.slipTooLarge(AudioShift.limit))
    }

    /// A shifted tone in the recorder's own system audio file is the rig's only when the rig shows it too: the relay's
    /// stamps slipped, or the tap offset moved between the marks before and after the run (or went unheard).
    @Test func aShiftedToneIsTheRigsOnlyWithTheRigsOwnEvidence() {
        #expect(AudioShift.rigMoved(slipLargest: 0.032, tapOffset: 0.0212, tapOffsetAfter: 0.0212))
        #expect(AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0822))
        // The tap offset moving by up to half a frame (1/60 s) is no evidence; clearly beyond it is.
        #expect(!AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0212 + 0.002))
        #expect(!AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0212 - AudioShift.limit / 2))
        #expect(AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0212 + AudioShift.limit + 0.001))
        #expect(AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0212 - AudioShift.limit - 0.001))
        #expect(!AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0212 + AudioShift.limit - 0.001))
        #expect(!AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0212 - AudioShift.limit + 0.001))
        #expect(AudioShift.tapOffsetMoved(0.0212, after: nil))
        #expect(AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: nil))
        #expect(!AudioShift.rigMoved(slipLargest: 0.001, tapOffset: 0.0212, tapOffsetAfter: 0.0213))
    }

    /// Each loud sound's copy: when the relay wrote it into the loopback device, by that device's time stamps, so its
    /// delay per sound is that less its onset; a tap block re-timed after it moves the copy, not the onset (seed 12,
    /// 2026-12-04: a run's tones relayed 66 ms early from the third on).
    @Test func theAudioRelayLineKeepsWhenItWroteEachLoudSoundsCopy() {
        var line = AudioRelayLine(delay: 0.3, sampleRate: 10, gain: 1, noise: 0, seed: 1, longestBlock: 4)
        var output = [Float](repeating: 0, count: 4)
        line.write([0, 0, 0.9, 0], frames: 4, at: 1.0)
        line.read(&output, frames: 4, at: 1.3)
        #expect(line.onsets == [1.2])
        #expect(line.copies == [1.5])
        line.write([0, 0, 0, 0], frames: 4, at: 1.4)
        line.write([0, 0, 0, 0.9], frames: 4, at: 1.8)
        line.write([0, 0, 0, 0], frames: 4, at: 2.2 + 0.2)
        line.read(&output, frames: 4, at: 2.1)
        line.read(&output, frames: 4, at: 2.5)
        #expect(line.onsets == [1.2, 2.1])
        #expect(line.copies.count == 2 && abs(line.copies[1] - 2.6) < 1e-9, "the later block's time stamp, 0.2 s late, moved it 0.2 s later")
    }

    /// A calibration tone peaks at 0.3 of full scale (`CalibrationAnalysis.toneLevel`): the relay must hear it start,
    /// as at 0.5 it heard none (2026-12-04, every run "copied no sound").
    @Test func theAudioRelayLineHearsACalibrationTone() {
        var line = AudioRelayLine(delay: 0.3, sampleRate: 10, gain: 1, noise: 0, seed: 1, longestBlock: 4)
        line.write([0, 0, 0.29, -0.3], frames: 4, at: 1.0)
        #expect(line.onsets == [1.2])
    }

    /// The relay's delay over a run's tones is the median of each copy less its onset; a run whose tones the relay
    /// delayed apart by more than half a frame has none (seed 12, 2026-12-04: saved 0.2655 s against 0.3316 s).
    @Test func theRelaysDelayOverARunIsJudgedOnlyWhenItsTonesAgree() {
        let even = RelayDelay.measure(onsets: [1, 2, 3], copies: [1.3, 2.3001, 3.2999])
        #expect(even.delay.map { abs($0 - 0.3) < 1e-9 } == true)
        let apart = RelayDelay.measure(onsets: [1, 2, 3], copies: [1.3, 2.3, 3.234])
        #expect(apart.delay == nil)
        #expect(abs(apart.spread - 0.066) < 1e-9)
        #expect(RelayDelay.measure(onsets: [1, 2], copies: [1.3]).delay.map { abs($0 - 0.3) < 1e-9 } == true, "a copy not yet written")
        #expect(RelayDelay.measure(onsets: [], copies: []).delay == nil)
    }

    /// The tap stamps what it hears about 21 ms later than the output plays it (once 11 ms earlier, measured
    /// 2026-12-04): the line keeps when each loud sound starts by the tap's time stamps, to measure that per start.
    @Test func theAudioRelayLineKeepsWhenEachLoudSoundStarts() {
        var line = AudioRelayLine(delay: 0.3, sampleRate: 10, gain: 1, noise: 0, seed: 1, longestBlock: 4)
        line.write([0, 0.1, 0.9, 0.9], frames: 4, at: 1.0)
        line.write([0.9, 0.9, 0.9, 0.9], frames: 4, at: 1.4)
        line.write([-0.9, 0, 0, 0], frames: 4, at: 1.8)
        #expect(line.onsets == [1.2], "a sound starts only after silence")
        line.write([0, 0, 0, 0], frames: 4, at: 2.2)
        line.write([0, 0.9, 0, 0], frames: 4, at: 2.6)
        #expect(line.onsets == [1.2, 2.7])
    }

    @Test func theTapOffsetIsWhenTheTapHeardEachMarkLessWhenItWasPlayed() {
        let played = [10.0, 10.25, 10.5, 10.75]
        #expect(TapOffset.measure(played: played, heard: [9.0] + played.map { $0 + 0.0213 } + [12.0]).map { abs($0 - 0.0213) < 1e-9 } == true)
        #expect(TapOffset.measure(played: played, heard: played.map { $0 - 0.0108 }).map { abs($0 + 0.0108) < 1e-9 } == true)
        #expect(TapOffset.measure(played: played, heard: played.dropLast().map { $0 + 0.0213 }) == nil, "a mark unheard")
        #expect(TapOffset.measure(played: played, heard: [10.0213, 10.2713, 10.5233, 10.7713]) == nil, "the marks disagree by 2 ms")
        #expect(TapOffset.measure(played: [], heard: []) == nil)
        let offsets = [0.0100, 0.0100, 0.0104, 0.0104]
        let even = TapOffset.measure(played: played, heard: zip(played, offsets).map { $0 + $1 })
        #expect(even.map { abs($0 - 0.0102) < 1e-9 } == true, "an even count: the mean of the middle two, \(String(describing: even))")
    }

    /// A sound starts at the first sample at the threshold or above after a quiet span below it.
    @Test func theSystemAudiosOnsetsAreItsLoudSoundsAfterQuiet() {
        var samples = [Float](repeating: 0, count: 100)
        samples[10] = 0.2; samples[12] = -0.3; samples[60] = 0.1; samples[61] = 0.04
        #expect(AudioShift.onsets(samples: samples, sampleRate: 100, startsAt: 5) == [5.1, 5.6])
    }

    /// Each calibration tone the system audio carries should start at its aimed time plus the tap offset; the VM's
    /// audio shifted by 32 and 61 ms mid-run under load (2026-12-04), and then the microphone's truth no longer holds.
    @Test func eachTonesShiftIsItsSystemAudioOnsetLessItsAimedTimeAndTheTapOffset() {
        let aimed = [5.0, 6.4, 7.7]
        let onsets = [5.0213, 5.4, 6.4210, 7.6894, 7.9]
        let shifts = AudioShift.shifts(aimed: aimed, onsets: onsets, tapOffset: 0.0213, from: 0)
        #expect(shifts.count == 3)
        #expect(zip(shifts, [0, -0.0003, -0.0319]).allSatisfy { abs($0 - $1) < 1e-9 })
        #expect(AudioShift.shifts(aimed: [9.0], onsets: onsets, tapOffset: 0.0213, from: 0).isEmpty, "a tone not heard")
        #expect(AudioShift.shifted(shifts).map { abs($0 + 0.0319) < 1e-9 } == true)
        #expect(AudioShift.shifted([0.001, -0.002]) == nil, "within half a frame")
    }

    /// A tone the system audio carries only later than its place, with nothing at its place, moved too: seed 12 lost
    /// the originals from the third tone on and showed only the relay's copies, 240 ms after the aimed times, while the
    /// loopback device heard every tone 66 ms early (2026-12-04).
    @Test func aToneHeardOnlyLateInTheSystemAudioShifted() {
        let shifts = AudioShift.shifts(aimed: [5.120, 8.049], onsets: [5.1416, 5.4516, 8.289], tapOffset: 0.0216, from: 0)
        #expect(shifts.count == 2)
        #expect(AudioShift.shifted(shifts).map { abs($0 - 0.2184) < 1e-9 } == true)
        #expect(AudioShift.shifts(aimed: [5.120], onsets: [6.4], tapOffset: 0.0216, from: 0).isEmpty, "the next tone's is no part of it")
    }

    /// A click played before the system audio file starts is no part of it, though the relay's copy of it is: the
    /// default output is the loopback device, so the system audio carries the relay's copies too, and the recording of
    /// 2026-12-04 began between a click and its copy 606 ms later.
    @Test func aClickWhosePlaceIsBeforeTheFileIsNotLookedFor() {
        let onsets = [9.629, 10.021, 10.629]
        #expect(AudioShift.shifts(aimed: [9.0, 10.0], onsets: onsets, tapOffset: 0.021, from: 9.5) == [0])
        #expect(AudioShift.heard(aimed: [9.0, 10.0], onsets: onsets, tapOffset: 0.021, from: 9.5) == [10.021])
    }

    /// A recording's file is placed by its timecode, whole frames, so against times of day the clicks keep one
    /// offset up to a frame (-26.7 ms on 2026-12-04, every click alike); what moved is a click away from the others.
    @Test func aClickMovedIsOneAwayFromTheOthersNotTheFilesPlace() {
        #expect(AudioShift.movedApart([-0.0267, -0.0265, -0.0268]) == nil)
        #expect(AudioShift.movedApart([-0.0267, -0.0265, 0.0100]).map { abs($0 - 0.0365) < 1e-9 } == true)
        #expect(AudioShift.movedApart([]) == nil)
        let even = AudioShift.movedApart([0, 0, 0.03, 0.05])
        #expect(even.map { abs($0 - 0.035) < 1e-9 } == true, "an even count: from the mean of the middle two, \(String(describing: even))")
    }

    /// The helper's output: when its tone's first sample played, and for each flash when its first frame went out and
    /// by which source: macOS's presented time, or where that is 0 the display link's target time.
    @Test func theFlashHelpersLinesGiveItsToneStartAndItsFlashesTimesWithTheirSource() {
        let helper = FlashHelperOutput(text: "flashing\ntone 100.5\nflash 101.53 presented\nflash 103.54 display-link\nother\n")
        #expect(helper.toneStart == 100.5)
        #expect(helper.flashes == [101.53, 103.54])
        #expect(helper.sources == ["presented", "display-link"])
    }

    /// Each click of the loopback device's file, placed by `recording.json`'s `started` and its `start`, must lie
    /// within half a frame and 1 ms either way (`microphoneCalibrationTolerance`) of when the flash helper played it;
    /// every click must have a played one within half a second, and at least `lineUpLeast` be found.
    @Test func eachLoopbackClickIsJudgedAgainstWhenItPlayed() {
        let half = EndToEndValues.microphoneCalibrationTolerance
        let toneStart = 100.5
        #expect(PlayedClicks.failure(heard: [101.5 - half + 1e-9, 102.5 + half - 1e-9, 103.5, 104.501], toneStart: toneStart) == nil, "both edges pass")
        #expect(PlayedClicks.failure(heard: [101.5, 102.5 + half + 0.0005, 103.5], toneStart: toneStart)
            == String(format: "click 2 of 3 lies %+.1f ms from when it played, outside half a frame either way", (half + 0.0005) * 1000))
        #expect(PlayedClicks.failure(heard: [101.5, 102.5, 103.5 - half - 0.0005], toneStart: toneStart)
            == String(format: "click 3 of 3 lies %+.1f ms from when it played, outside half a frame either way", -(half + 0.0005) * 1000))
        // Fault c (an audio input delay a frame too long) and g (applied twice, a relay delay of 0.25 s and more) stay red.
        #expect(PlayedClicks.failure(heard: [101.5, 102.5, 103.5].map { $0 - 1.0 / 30 }, toneStart: toneStart) != nil)
        #expect(PlayedClicks.failure(heard: [101.5, 102.5, 103.5].map { $0 - 0.271 }, toneStart: toneStart) != nil)
        #expect(PlayedClicks.failure(heard: [101.5, 102.5], toneStart: toneStart)
            == "2 of 2 clicks lie within half a second of a played one, fewer than \(EndToEndValues.lineUpLeast)")
        #expect(PlayedClicks.failure(heard: [99.0, 101.5, 102.5, 103.5], toneStart: toneStart)
            == "3 of 4 clicks lie within half a second of a played one", "a click before the tone started")
        // The tone clicks every second until the helper is stopped after the recording, past its last flash.
        #expect(PlayedClicks.failure(heard: [101.5, 102.5, 103.5, 120.5, 121.5], toneStart: toneStart) == nil)
    }

    /// The physical offset, reported beside the recording's: each flash as the test camera's input first saw it (the
    /// feed's screenshot) less the click it was flashed at, the latest at or before it, as played, with no tap offset:
    /// the microphone's calibrated value takes the tap offset out, so its clicks land at the played time.
    @Test func lipSyncsPhysicalOffsetIsTheFeedsFirstSightLessTheSoundsPlayedTime() {
        let physical = LipSync.physicalOffset(seen: [101.543, 103.541, 105.539], toneStart: 100.5)
        #expect(physical.map { abs($0 - 0.041) < 1e-9 } == true, "\(String(describing: physical))")
        #expect(LipSync.physicalOffset(seen: [], toneStart: 100.5) == nil)
    }

    /// The run log says how fast the feed took its screenshots and how many feed frames showed no new one.
    @Test func theRunLogSaysHowFastTheFeedTookItsScreenshots() {
        #expect(ScreenshotPace.rate(times: [1.0, 1.1, 1.2, 1.5], feedFramesWithoutNew: 3, feedFrames: 15)
                == "4 screen frames, 6.0 a second, at most 300 ms apart, 3 of 15 feed frames showed no new one")
        #expect(ScreenshotPace.rate(times: [1.0], feedFramesWithoutNew: 0, feedFrames: 0) == "1 screen frames, 0 of 0 feed frames showed no new one")
    }

    /// The feed asks for a screenshot earlier than its aim by the median of how late the recent stamps came after
    /// their asking, so a steady lag of the stamp does not push it into the next feed frame's slot.
    @Test func theFeedAsksEarlierByHowLateTheStampsCome() {
        let interval = 1.0 / 30
        #expect(ScreenshotPace.lead(late: [], interval: interval) == 0)
        #expect(ScreenshotPace.lead(late: [0.025, 0.030, 0.026, 0.090, 0.024], interval: interval) == 0.026)
        #expect(ScreenshotPace.lead(late: [0.2, 0.2, 0.2], interval: interval) == interval)
        #expect(ScreenshotPace.lead(late: [-0.2], interval: interval) == -interval)
    }

    /// The feed asks for each screenshot `lead` before its aim, never before now, never twice for one feed frame.
    @Test func theFeedAsksForEachFeedFramesScreenshotOnceAndNeverBeforeNow() {
        let interval = 1.0 / 30, feedDelay = 0.117
        for lead in [-interval, -0.01, 0, 0.026, interval] {
            var aimed = -Double.infinity, now = 100.0
            for _ in 0..<60 {
                let next = ScreenshotPace.ask(now: now, aimed: aimed, lead: lead, feedDelay: feedDelay, interval: interval)
                #expect(next.at >= now - 1e-9 && abs(next.aim - next.at - lead) < 1e-9, "lead \(lead): asked at \(next.at) for \(next.aim) at \(now)")
                #expect(next.aim - aimed > interval / 2, "lead \(lead): \(next.aim) after \(aimed) is one feed frame's twice")
                aimed = next.aim
                now = next.at + 0.012
            }
        }
    }

    /// One screenshot stamp aimed per feed frame, half a frame before the screen time it shows: feed frames lie on whole
    /// multiples of the frame interval and each shows the screen `feedDelay` earlier, so a screenshot stamped up to half
    /// a frame off its aim still belongs to its own feed frame. Feed delays off the frame grid, so a wrong delay term fails.
    @Test func theFeedsScreenshotsAimHalfAFrameBeforeTheScreenTimeOfEachFeedFrame() {
        let interval = 1.0 / 30
        for feedDelay in [0.117, 0.252] {
            for step in 0..<90 {
                let now = 100 + Double(step) * 0.01
                let aim = ScreenshotPace.next(atOrAfter: now, feedDelay: feedDelay, interval: interval)
                let frames = (aim + feedDelay + interval / 2) / interval
                #expect(abs(frames - frames.rounded()) < 1e-6, "\(aim) is not half a frame before a feed frame's screen time")
                #expect(aim >= now && aim - now < interval + 1e-9, "\(aim) is not the next aim at or after \(now)")
            }
        }
    }

    /// The recording on full calibration uses the calibration file of the last run: an earlier run's values must not
    /// stand in when the last saved none (a run not judged for an audio shift let a stale one through, 2026-12-04).
    @Test func theRecordingUsesOnlyTheLastRunsOwnValues() {
        var values = RecordedCalibration()
        values.ran(pictureDelay: 0.2, audioInputDelay: 0.358)
        #expect(values.last?.pictureDelay == 0.2 && values.last?.audioInputDelay == 0.358)
        values.ran(pictureDelay: 0.0667, audioInputDelay: nil)
        #expect(values.last == nil)
    }

    @Test func eachMicrophoneEffectIsItsKind() {
        var draws = SeededDraws(seed: 3)
        #expect(MicrophoneEffect.draw(.clean, using: &draws) == MicrophoneEffect(kind: .clean, gain: 1, noise: 0))
        #expect(MicrophoneEffect.draw(.silence, using: &draws) == MicrophoneEffect(kind: .silence, gain: 0, noise: 0))
        let low = MicrophoneEffect.draw(.low, using: &draws)
        #expect(low.noise == 0 && EndToEndValues.microphoneEffects[.low]!.contains(Double(low.gain)))
        let noise = MicrophoneEffect.draw(.noise, using: &draws)
        #expect(noise.gain == 1 && noise.noise > 0)
    }

    /// The saved picture delay carries the camera's half frame (calibration.md): it is judged against the truth,
    /// picture against picture, plus half the feed's frame interval, within one frame either way.
    @Test func theSavedPictureDelayIsJudgedAgainstTheTruthPlusHalfAFeedFrame() throws {
        let half = 0.5 / Double(TestCameraProtocol.framesPerSecond), frame = EndToEndValues.cameraCalibrationTolerance
        func saved(_ value: Double) throws -> JSONValue {
            try JSONValue(json: Data(#"{"cameras": [{"uniqueID": "cam", "pictureDelay": \#(value)}]}"#.utf8))
        }
        let truth = 0.1
        #expect(CalibrationJudge.camera(try saved(truth + half + frame - 0.0005), uniqueID: "cam", truth: truth).verdict == .right)
        #expect(CalibrationJudge.camera(try saved(truth + half - frame + 0.0005), uniqueID: "cam", truth: truth).verdict == .right)
        #expect(CalibrationJudge.camera(try saved(truth + half + frame + 0.0005), uniqueID: "cam", truth: truth).verdict == .wrong)
        #expect(CalibrationJudge.camera(try saved(truth + half - frame - 0.0005), uniqueID: "cam", truth: truth).verdict == .wrong)
    }

    @Test func aCalibrationValueIsRightWithinItsToleranceRefusedWhenAbsentElseWrong() throws {
        let file = try JSONValue(json: Data("""
            {"cameras": [{"uniqueID": "cam", "pictureDelay": 0.120}],
             "microphones": [{"uid": "mic", "audioInputDelay": 0.300}, {"uid": "deaf", "measurable": false}]}
            """.utf8))
        #expect(CalibrationJudge.camera(file, uniqueID: "cam", truth: 0.100).verdict == .right)
        #expect(CalibrationJudge.camera(file, uniqueID: "cam", truth: 0.150) == .init(verdict: .wrong, measured: 0.120))
        #expect(CalibrationJudge.camera(file, uniqueID: "other", truth: 0.1).verdict == .refused)
        #expect(CalibrationJudge.camera(nil, uniqueID: "cam", truth: 0.1).verdict == .refused)
        #expect(CalibrationJudge.microphone(file, uid: "mic", truth: 0.310).verdict == .right)
        #expect(CalibrationJudge.microphone(file, uid: "mic", truth: 0.320).verdict == .wrong)
        #expect(CalibrationJudge.microphone(file, uid: "deaf", truth: 0.3).verdict == .refused)
    }

    @Test func theTallyCountsEachVerdictPerEffect() {
        var tally = CalibrationTally()
        tally.add("camera dark", .right)
        tally.add("camera dark", .refused)
        tally.add("audio input noise", .wrong)
        #expect(tally.lines == ["audio input noise: 0 right, 0 refused, 1 wrong", "camera dark: 1 right, 1 refused, 0 wrong"])
    }

    /// Where the camera file shows each flash's feed frame against where the feed stamped it, each frame paired by its
    /// number: a frame the counter never shows is placed at the first later one; a flash before the file's first
    /// counter or after its last (the feed runs before and after the recording) is not judged.
    @Test func eachFeedFrameIsPlacedAgainstItsOwnStamp() {
        let counters: [Int?] = [nil, 10, 11, nil, 13, 14, 15, nil]
        let times = [0.9667, 1.0, 1.0333, 1.0667, 1.1, 1.1333, 1.1667, 1.2]
        let placed = PictureDelayTruth.placements(ofFeedFrames: [5, 11, 12, 15, 99], stamps: [0.2, 0.9333, 0.9667, 1.0667, 5],
                                                  counters: counters, times: times)
        #expect(placed.map { Int(($0 * 10_000).rounded()) } == [1000, 1333, 1000], "frame 12 shown first as 13: 1.1 less 0.9667")
        #expect(PictureDelayTruth.placements(ofFeedFrames: [11], stamps: [1], counters: [nil, nil], times: [1, 1.0333]).isEmpty)
    }

    /// Every flash's feed frame must lie within half a frame and 1 ms either way of its stamp less the picture delay
    /// (`cameraPlacementTolerance`): a frame shows at the tick nearest it, and the saved picture delay carries the
    /// camera's half frame. One outside fails the recording and is named; fewer than `lineUpLeast` judged fails too.
    @Test func everyFlashIsJudgedAgainstItsStamp() {
        let half = EndToEndValues.cameraPlacementTolerance
        #expect(abs(half - (1.0 / 60 + 0.001)) < 1e-12)
        #expect(PictureDelayTruth.placementFailure([0.1, 0.11, 0.09], pictureDelay: -0.1) == nil)
        #expect(PictureDelayTruth.placementFailure([-half, half, 0], pictureDelay: 0) == nil, "both edges pass")
        #expect(PictureDelayTruth.placementFailure([0.1, 0.1 + half + 0.0005, 0.1], pictureDelay: -0.1)
            == String(format: "flash 2 of 3: its feed frame lies %+.1f ms from where the feed stamped it less the picture delay, outside half a frame either way", (half + 0.0005) * 1000))
        #expect(PictureDelayTruth.placementFailure([0.1, 0.1, 0.1 - half - 0.0005], pictureDelay: -0.1)
            == String(format: "flash 3 of 3: its feed frame lies %+.1f ms from where the feed stamped it less the picture delay, outside half a frame either way", -(half + 0.0005) * 1000))
        // Fault e (camera frames 2 ticks late) and fault d (a picture delay of at least 100 ms not applied) stay red.
        #expect(PictureDelayTruth.placementFailure([0.1, 0.1 + 2.0 / 30, 0.1], pictureDelay: -0.1) != nil)
        #expect(PictureDelayTruth.placementFailure([0.1, 0.1, 0.1], pictureDelay: 0) != nil)
        #expect(PictureDelayTruth.placementFailure([0.1, 0.1], pictureDelay: -0.1)
            == "2 flashes' feed frames in the camera file, fewer than \(EndToEndValues.lineUpLeast)")
    }

    /// A check the rig skipped is no pass: below the least judged, the scenario fails and names the skips.
    @Test func tooFewJudgedFailsNamingTheSkips() {
        var count = JudgedCount(.microphoneRuns)
        count.judge()
        count.skip("run 2: the VM's audio shifted")
        count.skip("run 4: the relay's tap went unheard")
        #expect(count.line == "microphone runs: 1 judged, 2 skipped (run 2: the VM's audio shifted; run 4: the relay's tap went unheard)")
        #expect(count.failure(least: 1) == nil)
        #expect(count.failure(least: 2) == "microphone runs: too few judged: 1 of 3, at least 2, the rig's: run 2: the VM's audio shifted; run 4: the relay's tap went unheard")
        // Nothing skipped is nothing of the rig's: a check that failed on its own reason was not judged either.
        #expect(JudgedCount(.playedClicks).failure(least: 1) == "played clicks: too few judged: 0 of 0, at least 1, none skipped")
    }

    /// Every kind has its least for each calibration scenario, never above the checks it makes.
    @Test func eachScenarioNeedsSomeOfEachKindJudged() {
        for kind in JudgedCount.Kind.allCases {
            let recorded = EndToEndValues.leastJudged(kind, runs: 2, records: true)
            #expect(recorded >= 1)
            let fuzz = EndToEndValues.leastJudged(kind, runs: 6, records: false)
            #expect(fuzz <= 6)
        }
        #expect(EndToEndValues.leastJudged(.playedClicks, runs: 6, records: false) == 0)
        #expect(EndToEndValues.leastJudged(.microphoneRuns, runs: 6, records: false) >= 3)
        #expect(EndToEndValues.leastJudged(.cameraRuns, runs: 6, records: false) >= 5)
    }

    @Test func aFlashStartsWhereTheBrightnessRisesThroughTheMiddle() {
        let times = (0..<8).map { Double($0) / 30 }
        #expect(FlashOnsets.onsets(brightness: [0.1, 0.1, 0.9, 0.9, 0.1, 0.5, 0.9, 0.1], times: times) == [times[2], times[5]])
        #expect(FlashOnsets.onsets(brightness: [0.1, 0.2, 0.1], times: Array(times.prefix(3))).isEmpty)
        // A rise that stays lit longer than a flash, the screens coming back at a calibration run's end for about a
        // second, is no flash, counted in frames, whatever their capture times (a still screen's frames share one);
        // one at the file's end, too close to it to tell, still is.
        let long = (0..<80).map { Double($0) / 30 }
        let lifted = [0.1, 0.9, 0.1] + Array(repeating: 0.1, count: 10) + Array(repeating: 0.9, count: 28)
        #expect(FlashOnsets.onsets(brightness: lifted, times: Array(long.prefix(41))) == [long[1]])
        let held = Array(long.prefix(13)) + Array(repeating: long[13], count: 28)
        #expect(FlashOnsets.onsets(brightness: lifted, times: held) == [long[1]], "a still screen's held frame")
        #expect(FlashOnsets.onsets(brightness: Array(lifted.prefix(20)), times: Array(long.prefix(20))) == [long[1], long[13]])
    }

    /// An even number of flashes has the mean of its two middle delays as its median, not the upper one.
    @Test func theTruthOfAnEvenGroupIsTheMeanOfItsTwoMiddleOnes() {
        let screen = [5.0, 6.5, 8.0, 9.5]
        #expect(abs(PictureDelayTruth.delay(cameraFlashes: [5.1, 6.6, 8.3, 9.9], screenFlashes: screen)! - 0.2) < 1e-9)
        let seen = [10.0, 11.5, 13.0, 14.5]
        let lag = PictureDelayTruth.screenFileLag(screenFlashes: [10.01, 11.52, 13.04, 14.55], seen: seen, within: 9...16)
        #expect(abs(lag! - 0.03) < 1e-9, "\(String(describing: lag))")
        let split = [101.52, 102.52, 103.52, 104.52, 105.52, 106.54, 107.54, 108.54, 109.54, 110.54]
        #expect(abs(LipSync.physicalOffset(seen: split, toneStart: 100.5)! - 0.03) < 1e-9, "a 5 and 5 split")
        #expect(abs(ScreenshotPace.lead(late: [0.01, 0.03], interval: 1.0 / 30) - 0.02) < 1e-9)
        let relay = RelayDelay.measure(onsets: [1, 2], copies: [1.3, 2.3002])
        #expect(relay.delay.map { abs($0 - 0.3001) < 1e-9 } == true, "\(String(describing: relay.delay))")
    }

    /// The truth is picture against picture: each flash's first camera frame less the screen file's flash before it.
    @Test func thePictureDelayIsTheMedianOfTheCameraFlashesLessTheScreenFlashesBeforeThem() {
        let screen = [5.0, 6.5, 8.0, 9.5]
        let camera = [5.2, 6.7333, 8.2, 12.0]
        #expect(abs(PictureDelayTruth.delay(cameraFlashes: camera, screenFlashes: screen)! - 0.2) < 1e-9)
        #expect(PictureDelayTruth.delay(cameraFlashes: [], screenFlashes: screen) == nil)
        #expect(PictureDelayTruth.delay(cameraFlashes: [4.9], screenFlashes: screen) == nil)
    }

    /// The screen file's lag, against the flashes the feed saw in its own screenshots: each seen flash's nearest screen
    /// flash within half a second, less it, their median; either side may come first (a screenshot may come up to a frame late).
    @Test func theScreenFilesLagIsTheMedianOfItsFlashesLessTheNearestSeenOnes() {
        let seen = [10.0, 11.5, 13.0, 14.5]
        let screen = [10.02, 11.49, 13.03, 16.0]
        let span = 9.0...17.0
        #expect(abs(PictureDelayTruth.screenFileLag(screenFlashes: screen, seen: seen, within: span)! - 0.02) < 1e-9)
        #expect(PictureDelayTruth.screenFileLag(screenFlashes: [16.0], seen: seen, within: span) == nil, "fewer than half matched")
        #expect(PictureDelayTruth.screenFileLag(screenFlashes: screen, seen: [], within: span) == nil)
    }

    /// The screen file fails when its lag is over `screenFileLagLimit`, or when fewer than half the flashes the feed saw
    /// while it recorded are in it; a feed that saw none while it recorded is named as the rig's, and fails too.
    @Test func theScreenFileIsJudgedByItsLag() {
        let span = 9.0...17.0
        #expect(PictureDelayTruth.screenFileFailure(screenFlashes: [10.02, 11.49, 13.03], seen: [10, 11.5, 13], within: span) == nil)
        #expect(PictureDelayTruth.screenFileFailure(screenFlashes: [10.1, 11.6, 13.1], seen: [10, 11.5, 13], within: span)
            == "its flashes lie +100.0 ms from the feed's screenshots")
        #expect(PictureDelayTruth.screenFileFailure(screenFlashes: [16.0], seen: [10, 11.5, 13], within: span)
            == "fewer than half of the 3 flashes the feed saw while it recorded are in it within 500 ms")
        #expect(PictureDelayTruth.screenFileFailure(screenFlashes: [10.02], seen: [5, 20], within: span)
            == "the feed saw no flash while it recorded (the rig's), so it is not judged")
    }

    /// A flash the feed saw before the screen file's first frame or after its last is no evidence about the file: only
    /// those within its span count towards the half that must match.
    @Test func theScreenFilesLagCountsOnlyTheFlashesSeenWhileItRecorded() {
        let seen = [5.0, 6.0, 7.0, 10.0, 11.5]
        let screen = [10.02, 11.49]
        #expect(abs(PictureDelayTruth.screenFileLag(screenFlashes: screen, seen: seen, within: 9.0...12.0)! - 0.005) < 1e-9, "the mean of +20 ms and -10 ms")
        #expect(PictureDelayTruth.screenFileLag(screenFlashes: screen, seen: seen, within: 4.0...12.0) == nil, "2 of 5 matched")
    }

    /// ffprobe ends a key frame's line with a comma (its side data's empty field).
    @Test func everyFrameOfFfprobesListHasItsTime() {
        #expect(FfprobeFrames.times(csv: "0.000000,\n0.033333\n\n2.000000,\n") == [0, 0.033333, 2])
    }

    /// On capture times a camera's flash came between the capture of the last frame not showing it and the first one
    /// showing it: the rig takes the middle, by frame counter (the truth) or by brightness (the file's own flashes).
    @Test func aCamerasFlashLiesBetweenTheFramesBeforeAndShowingIt() {
        let counters: [Int?] = [10, 11, nil, 13, 14, 16]
        let times = [3.0, 3.030, 3.064, 3.101, 3.130, 3.170]
        let truth = PictureDelayTruth.betweenFrameTimes(ofFeedFrames: [11, 12, 15], counters: counters, times: times)
        #expect(zip(truth, [3.015, 3.0825, 3.150]).allSatisfy { abs($0 - $1) < 1e-12 }, "\(truth)")
        #expect(PictureDelayTruth.betweenFrameTimes(ofFeedFrames: [10], counters: counters, times: times) == [3.0], "no frame before the first")
        let seen = FlashOnsets.betweenFrames(brightness: [0.1, 0.1, 0.9, 0.9, 0.1, 0.9], times: times)
        #expect(zip(seen, [3.047, 3.150]).allSatisfy { abs($0 - $1) < 1e-12 }, "\(seen)")
    }

    /// A calibration run's file entry keeps each frame's capture time; a frame's place in it is its count of ticks.
    @Test func eachDecodedFrameGetsItsCaptureTime() {
        let kept = [5.001, 5.040, 5.040, 5.101]
        #expect(PictureDelayTruth.captureTimes(ofFrameTimes: [0, 1.0 / 30, 3.0 / 30 + 0.0004], kept: kept) == [5.001, 5.040, 5.101])
        #expect(PictureDelayTruth.captureTimes(ofFrameTimes: [4.0 / 30], kept: kept) == nil)
    }

    @Test func theFirstFrameShowingAFlashIsTheFirstWithItsFeedFrameOrALaterOne() {
        let counters: [Int?] = [10, 11, nil, 13, 14, 16]
        let times = (0..<6).map { 3.0 + Double($0) / 30 }
        #expect(PictureDelayTruth.frameTimes(ofFeedFrames: [11, 12, 15, 20], counters: counters, times: times) == [times[1], times[3], times[5]])
        #expect(PictureDelayTruth.frameTimes(ofFeedFrames: [4, 11], counters: counters, times: times) == [times[1]],
                "a flash before the file's first counter is not in the file")
    }

    @Test func aFedCameraExpectsAFileOfTheTurnedSizeAfterATakeover() {
        let expectation = CameraExpectation.fed(
            startsHeld: .landscape, actions: [(ChangeTimes(asked: 4, done: 4.1), .takeOver)], latestStart: 2, tolerance: 0.5)
        #expect(expectation.files.map(\.frameSize) == [[1280, 720], [720, 1280]])
        #expect(expectation.events.map(\.event) == ["camera frame size changed"])
        let stalled = CameraExpectation.fed(
            startsHeld: .portrait,
            actions: [(ChangeTimes(asked: 4, done: 4), .stall(seconds: 3)), (ChangeTimes(asked: 10, done: 10), .stall(seconds: 12))],
            latestStart: 2, tolerance: 0.5)
        #expect(stalled.files.map(\.frameSize) == [[720, 1280], [720, 1280]])
        #expect(stalled.events.map(\.event) == ["camera stalled", "camera stall ended", "camera stalled", "camera stream failed"])
        let turned = CameraExpectation.fed(
            startsHeld: .portrait, actions: [(ChangeTimes(asked: 5, done: 5), .turn(to: .landscape))], latestStart: 2, tolerance: 0.5)
        #expect(turned.files.map(\.frameSize) == [[720, 1280], [1280, 720]])
    }
}
