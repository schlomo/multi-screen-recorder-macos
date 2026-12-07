import Foundation
import Testing
@testable import RecorderLogic

extension Simulations {
    /// A camera's flashes are found in the mean brightness of the regions that follow them, or in the whole picture; in
    /// none when no part of the picture follows them (D94).
    @Suite(.timeLimit(.minutes(3))) struct FlashSignalTests {
        static let aimed = [2.0, 3.4, 4.9, 6.2, 7.7, 9.0, 10.5, 11.8, 13.3, 14.6]
        static let times = (0..<480).map { Double($0) / 30 }

        /// Per frame, 144 regions at 0.4 with noise of up to `noise` either way, from a fixed seed.
        private func regions(noise: Double) -> [[Double]] {
            var random = SeededRandom(seed: 94)
            return Self.times.map { _ in (0..<144).map { _ in 0.4 + Double.random(in: -noise...noise, using: &random) } }
        }

        /// `regions` lit by `rise` for 3 frames from `after` each of `flashes`.
        private func lighting(_ frames: inout [[Double]], regions: [Int], by rise: Double, after: Double, flashes: [Double] = aimed) {
            for (frame, time) in Self.times.enumerated() where flashes.contains(where: { time >= $0 + after && time < $0 + after + 0.1 }) {
                for region in regions { frames[frame][region] += rise }
            }
        }

        private func signal(_ frames: [[Double]]) throws -> CalibrationAnalysis.FlashSignal {
            try #require(CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed).signal)
        }

        private func agreement(_ signal: CalibrationAnalysis.FlashSignal) -> CalibrationAnalysis.Agreement? {
            signal.agreement(times: Self.times, aimed: Self.aimed)
        }

        /// Whether `frames` give an accepted delay, and which.
        private func accepted(_ frames: [[Double]], times: [Double] = Self.times, aimed: [Double] = Self.aimed) -> Double? {
            guard let signal = CalibrationAnalysis.flashSignal(times: times, regions: frames, aimed: aimed).signal,
                  let found = signal.agreement(times: times, aimed: aimed),
                  CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays) else { return nil }
            return found.delay
        }

        /// The seeds of 1 to 20 whose `frames` give an accepted delay more than a frame of the recording from `delay`.
        private func seedsWithAWrongDelay(delay: Double, _ frames: (inout SeededRandom) -> [[Double]]) -> [Int] {
            (1...20).filter { seed in
                var random = SeededRandom(seed: UInt64(seed))
                return accepted(frames(&random)).map { abs($0 - delay) > CalibrationAnalysis.agreementOfFrameTimes } ?? false
            }
        }

        /// Per frame, a wobble with a spread of about `spread`, each frame keeping `1 - 1 / frames` of the last.
        private func wobble(spread: Double, frames: Double, using random: inout SeededRandom) -> [Double] {
            let keep = 1 - 1 / frames
            var value = 0.0
            return Self.times.map { _ in
                value = keep * value + (1 - keep * keep).squareRoot() * spread * Double.random(in: -1.7...1.7, using: &random)
                return value
            }
        }

        /// A series of one region, as the whole-picture fixtures are, is its own whole picture. Read with their own rise
        /// needed (0.022 and 0.033), the BRIO series show more of their flashes than at a screen's 0.04 (see
        /// `CalibrationAnalysisTests`: 7 and 9 of 10 at 54 and 63 ms), at about the same delays.
        @Test func oneRegionIsTheWholePicture() throws {
            for (times, lumas, aimed, agreeing, delay) in [
                (BrioFlashSeries.times, BrioFlashSeries.lumas, BrioFlashSeries.aimed, 9, 0.0543),
                (BrioReboundSeries.times, BrioReboundSeries.lumas, BrioReboundSeries.aimed, 10, 0.0638),
            ] {
                let signal = try #require(CalibrationAnalysis.flashSignal(times: times, regions: lumas.map { [$0] }, aimed: aimed).signal)
                #expect(signal.lumas == lumas)
                #expect(signal.text == "the whole picture")
                #expect(signal.needed == CalibrationAnalysis.riseNeeded(times: times, lumas: lumas, aimed: aimed))
                let found = try #require(signal.agreement(times: times, aimed: aimed))
                #expect(found.agreeing == agreeing && abs(found.delay - delay) < 0.001, "\(found)")
            }
        }

        /// The owner's cameras facing the room, no paper (see `RoomFlashSeries`, `QuietRoomOsmoSeries`, `FaintRoomSeries`),
        /// timed against the screen files' flashes where the fixture has them (against the aimed times they were 86 and 186
        /// ms at 20:54, 92.3 and 198 ms at 21:25: the screens' lag of 16 to 65 ms each flash): on ticks the BRIO 2 frames,
        /// the Osmo 5 frames, in both runs; timed where each flash crosses halfway up (see `halfwayCrossing`), 13 to 23 ms
        /// less, the Osmo with 9 of 10 agreeing, as its delays span more than the span rule keeps. The Osmo at 21:14, against its Wacom file alone, is 4 frames: its flashes come 4 to 5
        /// frames after a screen's, and against one screen only the 20:54 and 21:25 runs read 133.3 ms too. The regions facing the screens show all 10 flashes, in the lamp-lit Osmo of `FaintRoomSeries` only 3 to 4
        /// brightness levels high, but its picture is still between them. For the BRIO of `RoomFlashSeries` the mean of all
        /// the regions kept shows too few at a screen's rise needed, as the whole picture did before regions were chosen.
        @Test(arguments: [
            ("BRIO", RoomFlashSeries.times, RoomFlashSeries.aimed, RoomFlashSeries.screens, RoomFlashSeries.brio, "2 of 20 regions", 0.04236, true, 10),
            ("Osmo", RoomFlashSeries.times, RoomFlashSeries.aimed, RoomFlashSeries.screens, RoomFlashSeries.osmo, "3 of 17 regions", 0.14636, false, 9),
            ("Osmo, lamp-lit", QuietRoomOsmoSeries.times, QuietRoomOsmoSeries.aimed, QuietRoomOsmoSeries.screens, QuietRoomOsmoSeries.osmo, "9 of 11 regions", 0.11880, false, 10),
            ("BRIO, lamp-lit", FaintRoomSeries.times, FaintRoomSeries.aimed, FaintRoomSeries.screens, FaintRoomSeries.brio, "the whole picture", 0.05035, false, 10),
            // Its delays span 4 to 6 frames: the span rule (decisions log, 2026-12-04) keeps 9 of 10.
            ("Osmo, lamp-lit, faint", FaintRoomSeries.times, FaintRoomSeries.aimed, FaintRoomSeries.screens, FaintRoomSeries.osmo, "12 of 14 regions", 0.14936, false, 9),
        ])
        func aCameraFacingTheRoomIsCalibratedByTheRegionsFacingTheScreens(
            camera: String, times: [Double], aimed: [Double], screens: [[Double]]?, regions: [[Double]], used: String, delay: Double, wholeFails: Bool, agreeing: Int
        ) throws {
            let signal = try #require(CalibrationAnalysis.flashSignal(times: times, regions: regions, aimed: aimed).signal)
            #expect(signal.text == used, "\(camera)")
            let found = try #require(screens.map {
                signal.agreement(times: times, aimed: aimed, screenFlashes: CalibrationAnalysis.screenFlashes($0, aimed: aimed))
            } ?? signal.agreement(times: times, aimed: aimed))
            #expect(CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays), "\(camera): \(found)")
            #expect(found.agreeing == agreeing, "\(camera): \(found)")
            #expect(abs(found.delay - delay) < 0.001, "\(camera): \(found)")
            guard wholeFails else { return }
            let whole = CalibrationAnalysis.wholePicture(regions)
            let wholeFlashes = CalibrationAnalysis.flashes(times: times, lumas: whole, aimed: aimed, needed: CalibrationAnalysis.screenFlashRiseNeeded)
            let wholeFound = CalibrationAnalysis.delay(of: wholeFlashes, aimed: aimed, within: CalibrationAnalysis.agreementOfFrameTimes)
            #expect(wholeFound.map { !CalibrationAnalysis.accepts($0, within: Calibration.pictureDelays) } ?? true, "\(camera): \(String(describing: wholeFound))")
        }

        /// A region where someone moves at 4 of the 10 flashes, at the same time after each, rises more there than the
        /// flash does, but not at most flashes, so it does not follow them.
        @Test func motionInOneRegionAtFourFlashesIsNotUsed() throws {
            var frames = regions(noise: 0.005)
            lighting(&frames, regions: [60, 61, 76, 77], by: 0.1, after: 0.2)
            lighting(&frames, regions: [100], by: 0.4, after: 0.05, flashes: Array(Self.aimed.prefix(4)))
            let signal = try signal(frames)
            #expect(signal.text == "4 of 144 regions")
            let found = try #require(agreement(signal))
            #expect(found.agreeing == 10, "\(found)")
            #expect(abs(found.delay - 0.2) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
        }

        /// A screen filling 2 of the 144 regions: the whole picture rises too little, those regions rise far enough.
        @Test func aFlashSeenInASmallRegionIsFoundWhereTheWholePictureMissesIt() throws {
            var frames = regions(noise: 0.005)
            lighting(&frames, regions: [70, 71], by: 0.2, after: 0.15)
            let whole = CalibrationAnalysis.wholePicture(frames)
            let wholeNeeded = CalibrationAnalysis.riseNeeded(times: Self.times, lumas: whole, aimed: Self.aimed)
            #expect(CalibrationAnalysis.flashes(times: Self.times, lumas: whole, aimed: Self.aimed, needed: wholeNeeded).isEmpty)
            let signal = try signal(frames)
            #expect(signal.text == "2 of 144 regions")
            let found = try #require(agreement(signal))
            #expect(found.agreeing == 10 && abs(found.delay - 0.15) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
        }

        /// A flash too faint for any one noisy region is still clear in the mean of all: the whole picture is used.
        @Test func aFlashOnlyTheWholePictureShowsIsFoundThere() throws {
            var frames = regions(noise: 0.03)
            lighting(&frames, regions: Array(0..<144), by: 0.03, after: 0.15)
            let signal = try signal(frames)
            #expect(signal.text == "the whole picture")
            let found = try #require(agreement(signal))
            #expect(found.agreeing >= CalibrationAnalysis.signalsNeeded && abs(found.delay - 0.15) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
        }

        @Test func noiseWithoutAFlashGivesNone() {
            let (signal, refusal, _) = CalibrationAnalysis.flashSignal(times: Self.times, regions: regions(noise: 0.02), aimed: Self.aimed)
            #expect(signal == nil)
            #expect(refusal == CalibrationAnalysis.Refusal(kind: .noSignal, chosen: nil))
        }

        /// A flash keeps the screens white for `flashLength`, 3 frames: a brightening after each flash lasting 5 frames or
        /// more (a person reacting, without a flash in view) falls back too late to follow the flashes.
        @Test(arguments: [0.167, 0.2])
        func aBrighteningLongerThanAFlashIsNoFollower(length: Double) {
            var frames = regions(noise: 0.0005)
            for (frame, time) in Self.times.enumerated() where Self.aimed.contains(where: { time >= $0 + 0.24 && time < $0 + 0.24 + length }) {
                for region in [20, 21, 36, 37] { frames[frame][region] += 0.05 }
            }
            #expect(CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed).refusal?.kind == .noSignal)
        }

        /// A sheet of paper held up: every region shows a flash, and the picture brightens once in one search window, as
        /// briefly as a flash but by less than `otherDelayShare` of the flashes' rise. That rise at another delay is no
        /// reason to doubt them.
        @Test(arguments: [(0.5, 0.012), (0.1, 0.02)])
        func oneSmallBrighteningBesideTheFlashesIsNoOtherDelay(flash: Double, brightening: Double) {
            var frames = regions(noise: 0.0035)
            lighting(&frames, regions: Array(0..<144), by: flash, after: 0.15)
            for (frame, time) in Self.times.enumerated() where time >= Self.aimed[5] + 0.5 && time < Self.aimed[5] + 0.6 {
                for region in 0..<144 { frames[frame][region] += brightening }
            }
            #expect(accepted(frames).map { abs($0 - 0.15) < CalibrationAnalysis.agreementOfFrameTimes } == true)
        }

        /// Two regions see each flash at one delay, but at 4 flashes one stays lit past it (someone leaning into the
        /// light), each at other flashes: each follows the flashes, their mean only at the 2 flashes where neither stays.
        /// The refusal keeps the stronger region's brightness, 51's, for the row's count.
        @Test func regionsSeeingTheFlashesUnevenlyAreRefused() throws {
            var frames = regions(noise: 0.0005)
            for (index, aimed) in Self.aimed.enumerated() {
                for (region, stays, rise) in [(50, 6..<10, 0.1), (51, 0..<4, 0.11)] {
                    let (rise, length) = stays.contains(index) ? (rise + 0.02, 0.5) : (rise, 0.1)
                    for (frame, time) in Self.times.enumerated() where time >= aimed + 0.1 && time < aimed + 0.1 + length { frames[frame][region] += rise }
                }
            }
            let (signal, refusal, why) = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
            #expect(signal == nil)
            #expect(refusal?.kind == .flashesUneven, "\(why)")
            let chosen = try #require(refusal?.chosen)
            #expect(chosen.lumas == frames.map { $0[51] })
            #expect(chosen.agreement(times: Self.times, aimed: Self.aimed)?.agreeing == 10)
        }

        /// Regions that keep moving rise somewhere in most search windows, but not at one delay after most flashes: a
        /// person moving (3 regions jumping up to 0.1 either way each frame, or 6 drifting with a spread of 0.1), a lamp
        /// flickering at 10 Hz. Every seed is tried, as a chance delay is what this guards against.
        @Test(arguments: ["jumping", "drifting", "flickering"])
        func restlessRegionsGiveNoDelay(motion: String) {
            let accepted = (1...40).filter { seed in
                var frames = regions(noise: 0.02)
                var random = SeededRandom(seed: UInt64(seed))
                var drift = 0.0
                let phase = Double.random(in: 0..<(2 * Double.pi), using: &random)
                for (frame, time) in Self.times.enumerated() {
                    switch motion {
                    case "jumping": for region in [30, 31, 46] { frames[frame][region] += Double.random(in: -0.1...0.1, using: &random) }
                    case "drifting":
                        drift = 0.8 * drift + 0.6 * 0.1 * Double.random(in: -1.7...1.7, using: &random)
                        for region in 60..<66 { frames[frame][region] += drift }
                    default: for region in 0..<4 { frames[frame][region] += 0.04 * sin(2 * Double.pi * 10 * time + phase) }
                    }
                }
                return self.accepted(frames) != nil
            }
            #expect(accepted.isEmpty, "\(motion): seeds \(accepted)")
        }

        /// The auto-exposure dimming every region after each flash and climbing back above where it was (30 bright
        /// regions): that rebound follows the flashes too, but climbs out of a dip, so it is no flash. A flash in 6
        /// regions before it is found; without one, nothing is.
        @Test(arguments: [0.08, 0])
        func anAutoExposureReboundIsNoFlash(flash: Double) {
            var frames = regions(noise: 0.004)
            var gain = [Double](repeating: 1, count: Self.times.count)
            for aimed in Self.aimed {
                let start = Self.times.firstIndex { $0 >= aimed + 0.1 }!
                for step in 0..<3 { gain[start + 1 + step] = 1 - 0.15 * Double(step + 1) / 3 }
                for step in 0..<4 { gain[start + 4 + step] = 0.85 + 0.21 * Double(step + 1) / 4 }
                for step in 0..<10 { gain[start + 8 + step] = 1 + 0.06 * (1 - Double(step + 1) / 10) }
            }
            for frame in frames.indices {
                for region in 0..<30 { frames[frame][region] += 0.45 }
                for region in 0..<144 { frames[frame][region] *= gain[frame] }
            }
            lighting(&frames, regions: [100, 101, 102, 116, 117, 118], by: flash, after: 0.1)
            let delay = accepted(frames)
            if flash > 0 {
                #expect(delay.map { abs($0 - 0.1) < CalibrationAnalysis.agreementOfFrameTimes } == true, "\(String(describing: delay))")
            } else {
                #expect(delay == nil, "\(String(describing: delay))")
            }
        }

        /// The BRIO's auto-exposure and a moving page make its frames between the flashes anything but still: its rise
        /// needed is `flashNoiseFactor` times its quiet rise, well above the floor, below its flashes' rises.
        @Test(arguments: [
            (BrioFlashSeries.times, BrioFlashSeries.lumas, BrioFlashSeries.aimed, 0.0055),
            (BrioReboundSeries.times, BrioReboundSeries.lumas, BrioReboundSeries.aimed, 0.0082),
        ])
        func aRestlessSignalNeedsMore(times: [Double], lumas: [Double], aimed: [Double], quiet: Double) {
            let measured = CalibrationAnalysis.quietRise(times: times, lumas: lumas, aimed: aimed)
            #expect(abs(measured - quiet) < 0.0005, "\(measured)")
            #expect(CalibrationAnalysis.riseNeeded(times: times, lumas: lumas, aimed: aimed) == CalibrationAnalysis.flashNoiseFactor * measured)
        }

        /// The frames before the first flash and after the last, where the screens go black and come back, are not
        /// between the flashes: a picture still between them needs only the floor, however it changes there.
        @Test func theQuietRiseIsMeasuredBetweenTheFlashesOnly() {
            var lumas = regions(noise: 0.0005).map { $0[0] }
            for (frame, time) in Self.times.enumerated() where time < Self.aimed[0] - 0.5 || time > Self.aimed.last! + 1 {
                lumas[frame] += frame % 2 == 0 ? 0.1 : 0
            }
            #expect(CalibrationAnalysis.riseNeeded(times: Self.times, lumas: lumas, aimed: Self.aimed) == CalibrationAnalysis.flashRiseFloor)
        }

        @Test func aStillSignalNeedsTheFloor() {
            let lumas = regions(noise: 0.0005).map { $0[0] }
            #expect(CalibrationAnalysis.quietRise(times: Self.times, lumas: lumas, aimed: Self.aimed) < 0.002)
            #expect(CalibrationAnalysis.riseNeeded(times: Self.times, lumas: lumas, aimed: Self.aimed) == 0.01)
        }

        /// A clean step of 0.02, half what a noisy signal needs, is a flash in a still picture.
        @Test func aStillSignalsSmallCleanStepIsFound() throws {
            var frames = regions(noise: 0.0005).map { [$0[0]] }
            lighting(&frames, regions: [0], by: 0.02, after: 0.18)
            let lumas = frames.map { $0[0] }
            #expect(CalibrationAnalysis.flashes(times: Self.times, lumas: lumas, aimed: Self.aimed, needed: CalibrationAnalysis.screenFlashRiseNeeded).isEmpty)
            let signal = try signal(frames)
            #expect(signal.needed == CalibrationAnalysis.flashRiseFloor)
            let found = try #require(agreement(signal))
            #expect(found.agreeing == 10 && abs(found.delay - 0.18) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
            let detail = try #require(CalibrationAnalysis.flashDetails(times: Self.times, lumas: lumas, aimed: [2.0], needed: 0.03).first)
            #expect(detail.text.hasSuffix(", 0.030 needed"), "\(detail.text)")
        }

        @Test func noFramesFollowNoFlash() {
            #expect(CalibrationAnalysis.flashSignal(times: [], regions: [], aimed: Self.aimed).signal == nil)
        }

        /// A camera lagging further, 0.3 s, is found too: every delay up to `longestDelay` is tried.
        @Test func aFlashSeenLateIsFound() {
            var frames = regions(noise: 0.005)
            lighting(&frames, regions: [70, 71, 86, 87], by: 0.1, after: 0.3)
            #expect(accepted(frames).map { abs($0 - 0.3) < CalibrationAnalysis.agreementOfFrameTimes } == true)
        }

        /// Regions dimming by `dip` after each flash and climbing back to `above` where they were, before the screens'
        /// light reaches the regions facing them: a climb out of a dip that ends less than its rise needed above where it
        /// was, or out of a deeper dip than `noDipShare` of it, is no follower, so the later flash is found.
        @Test(arguments: [(0.002, 0.009), (0.004, 0.011)])
        func aClimbOutOfADipIsNoFollower(dip: Double, above: Double) throws {
            var frames = regions(noise: 0.0005)
            for (frame, time) in Self.times.enumerated() {
                let since = Self.aimed.last { $0 <= time }.map { time - $0 } ?? 1
                for region in [20, 21] { frames[frame][region] = 0.4 + (since >= 0.03 && since < 0.1 ? -dip : since >= 0.1 && since < 0.2 ? above : 0) }
            }
            lighting(&frames, regions: [100, 101, 116, 117], by: 0.1, after: 0.25)
            let signal = try signal(frames)
            #expect(signal.text == "4 of 144 regions")
            #expect(accepted(frames).map { abs($0 - 0.25) < CalibrationAnalysis.agreementOfFrameTimes } == true)
        }

        /// Regions climbing after each flash, as an auto-exposure does: for 4 frames, rising less than they need within
        /// `flashRiseFrames` frames, or for 3, halfway up only in the third. They do not follow the flashes and are not
        /// used with the regions facing the screens.
        @Test(arguments: [([0.0055, 0.006, 0.0072, 0.0108], 0.2), ([0.004, 0.005, 0.011], 0.16)])
        func aSlowClimbIsNotUsedWithAFlash(climb: [Double], after: Double) throws {
            var frames = regions(noise: 0.0005)
            for (frame, time) in Self.times.enumerated() {
                let since = Self.aimed.last { $0 <= time }.map { time - $0 } ?? 1
                let step = Int(((since - after) * 30).rounded(.down))
                for region in [20, 21] { frames[frame][region] = 0.4 + (since >= after && step < climb.count ? climb[step] : 0) }
            }
            lighting(&frames, regions: [100, 101, 116, 117], by: 0.013, after: 0.2)
            let (signal, _, why) = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
            #expect(signal?.text == "4 of 144 regions", "\(why)")
        }

        /// Restless regions the flash lights too (the screens in view of a camera that wobbles): the flash rises at
        /// varying times, the regions at other delays too. Refused or timed right, never a wrong delay.
        @Test func aFlashInRestlessRegionsGivesNoWrongDelay() {
            let seeds = seedsWithAWrongDelay(delay: 0.19) { random in
                var frames = regions(noise: 0.002)
                let shared = wobble(spread: 0.08, frames: 5, using: &random)
                for frame in frames.indices { for region in [100, 101, 102, 116, 117, 118] { frames[frame][region] += shared[frame] } }
                lighting(&frames, regions: [100, 101, 102, 116, 117, 118], by: 0.2, after: 0.19)
                return frames
            }
            #expect(seeds.isEmpty, "seeds \(seeds)")
        }

        /// A flash in 6 regions and, 0.1 or 0.15 s after it, a reaction to it in 4 others (someone moving): with a flash
        /// of 0.02 the reaction follows later and more strongly, so the flash's regions are doubtful; with one of 0.007,
        /// below any region's rise needed, the flash follows more than `fainterFollowerLeadFrames` frames earlier and more faintly
        /// than the reaction. The camera saw the flashes at two delays: refused, its row showing how many flashes of
        /// the chosen brightness agree.
        @Test(arguments: [(0.02, 0.24), (0.007, 0.24), (0.007, 0.19)])
        func aFlashWithALaterStrongerOrAnEarlierFainterFollowerIsRefused(flash: Double, reaction: Double) {
            var frames = regions(noise: 0.0005)
            lighting(&frames, regions: [100, 101, 102, 116, 117, 118], by: flash, after: 0.09)
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: reaction)
            let (signal, refusal, why) = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
            #expect(signal == nil)
            #expect(refusal?.kind == .flashesAtTwoDelays, "\(why)")
            #expect(refusal?.chosen?.agreement(times: Self.times, aimed: Self.aimed)?.agreeing == 10, "\(why)")
        }

        /// A faint flash in 6 regions and, 0.12 to 0.18 s later, a stronger reaction to it in 4 others (someone
        /// moving): refused or timed right, never the reaction's delay.
        @Test func aLaterStrongerFollowerGivesNoWrongDelay() {
            let seeds = seedsWithAWrongDelay(delay: 0.09) { random in
                var frames = regions(noise: 0.002)
                lighting(&frames, regions: [100, 101, 102, 116, 117, 118], by: 0.02, after: 0.09)
                for aimed in Self.aimed {
                    lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: 0.24 + Double.random(in: -0.03...0.03, using: &random), flashes: [aimed])
                }
                return frames
            }
            #expect(seeds.isEmpty, "seeds \(seeds)")
        }

        /// A faint flash in 6 regions while 30 bright regions dim a little after it and climb back past where they were
        /// (an auto-exposure overshooting): refused or timed right, never the overshoot's delay.
        @Test func aShallowDipWithOvershootGivesNoWrongDelay() {
            let seeds = seedsWithAWrongDelay(delay: 0.1) { random in
                var frames = regions(noise: 0.002)
                for frame in frames.indices { for region in 0..<30 { frames[frame][region] = 0.85 + frames[frame][region] - 0.4 } }
                for aimed in Self.aimed {
                    let start = Self.times.firstIndex { $0 >= aimed + 0.1 + Double.random(in: 0...0.03, using: &random) }!
                    for step in 0..<4 { for region in 0..<30 { frames[start + step][region] *= 0.99 } }
                    for step in 4..<10 { for region in 0..<30 { frames[start + step][region] *= 1.03 } }
                }
                lighting(&frames, regions: [100, 101, 102, 116, 117, 118], by: 0.02, after: 0.1)
                return frames
            }
            #expect(seeds.isEmpty, "seeds \(seeds)")
        }

        /// A camera seeing each flash 0.1 s after the screens show it, the screens showing the flashes 0, 1 or 2 frames
        /// after their aimed times, unevenly: against the aimed times its flashes spread over 2 frames, against the screen
        /// files' flashes all 10 agree on its own 0.1 s, less half a frame: a one-frame jump is timed halfway from the frame
        /// before (see `halfwayCrossing`).
        @Test func aCamerasDelayIsMeasuredAgainstTheScreenFilesFlashes() throws {
            let lags = [0, 1, 2, 1, 0, 1, 2, 1, 0, 1].map { Double($0) / 30 }
            var frames = regions(noise: 0.0005)
            for (aimed, lag) in zip(Self.aimed, lags) {
                lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: 0.085 + lag, flashes: [aimed])
            }
            let signal = try signal(frames)
            let screens = [zip(Self.aimed, lags).map { aimed, lag in Self.times.first { $0 >= aimed + lag - 0.001 }! }]
            let againstTheScreens = try #require(signal.agreement(
                times: Self.times, aimed: Self.aimed, screenFlashes: CalibrationAnalysis.screenFlashes(screens, aimed: Self.aimed)))
            #expect(againstTheScreens.agreeing == 10)
            let halfAFrame = CalibrationAnalysis.frameDuration / 2
            #expect(abs(againstTheScreens.delay - (0.1 - halfAFrame)) < 0.001, "\(againstTheScreens)")
            let againstTheAimedTimes = try #require(agreement(signal))
            #expect(abs(againstTheAimedTimes.delay - (0.1 - halfAFrame)) > 0.02, "\(againstTheAimedTimes)")
            let oneScreenFlashMissing = [screens[0].enumerated().filter { $0.offset != 3 }.map(\.element)]
            #expect(signal.agreement(
                times: Self.times, aimed: Self.aimed, screenFlashes: CalibrationAnalysis.screenFlashes(oneScreenFlashMissing, aimed: Self.aimed))?.agreeing == 9)
        }

        /// File starts the frame-count limits are tried at: a following delay is a frame time less an aimed time, so a
        /// limit at a whole frame would be decided by float rounding, differently at different starts (at 12.58 s a lead
        /// of one frame came out as more than one).
        static let fileStarts = [0, 0.1234, 3.7, 12.58]

        /// `flashSignal` of `frames` in a file starting `start` into the recording, the flashes as late and aimed 0.01 s
        /// later, off the frames' ticks as a run's aimed times are (on them, which frame is at a delay is float rounding too).
        private func flashSignal(_ frames: [[Double]], start: Double) -> (signal: CalibrationAnalysis.FlashSignal?, refusal: CalibrationAnalysis.Refusal?, why: String) {
            CalibrationAnalysis.flashSignal(times: Self.times.map { $0 + start }, regions: frames, aimed: Self.aimed.map { $0 + start + 0.01 })
        }

        /// The frames from 0.085 s after the flash at which a brightening starts, as an `after` of `lighting`.
        private static let frameStarts = [0.085, 0.115, 0.15]

        /// A flash of 0.007 in 6 regions from the frame after 0.085 s, below any region's rise needed, and a brightening of
        /// 0.05 in 4 others `early` and `late` frames later, at 5 flashes each: leading it by half a frame at most (the
        /// frames of a screen's light falling apart) the fainter follower is no second delay; by a frame (a blink at its
        /// earliest) or more it is.
        @Test(arguments: [(0, 0, false), (0, 1, false), (1, 1, true), (1, 2, true)], fileStarts)
        func aFainterFollowerMoreThanHalfAFrameEarlierIsRefused(frames lead: (early: Int, late: Int, refused: Bool), start: Double) {
            var frames = regions(noise: 0.0005)
            lighting(&frames, regions: [100, 101, 102, 116, 117, 118], by: 0.007, after: Self.frameStarts[0])
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: Self.frameStarts[lead.early], flashes: Array(Self.aimed[..<5]))
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: Self.frameStarts[lead.late], flashes: Array(Self.aimed[5...]))
            let (signal, refusal, why) = flashSignal(frames, start: start)
            #expect(refusal?.kind == (lead.refused ? .flashesAtTwoDelays : nil), "\(why)")
            #expect((signal == nil) == lead.refused, "\(why)")
        }

        /// 4 regions lit by 0.08 from the frame after 0.085 s and 4 others by 0.05 `early` and `late` frames later, at 5
        /// flashes each: a frame later they follow first too, both kept; a frame and a half or two later they follow
        /// later, more faintly, and only the first 4 are used.
        @Test(arguments: [(1, 1, "8 of 144 regions"), (1, 2, "4 of 144 regions"), (2, 2, "4 of 144 regions")], fileStarts)
        func regionsFollowingAFrameAfterTheEarliestFollowFirst(frames later: (early: Int, late: Int, used: String), start: Double) {
            var frames = regions(noise: 0.0005)
            lighting(&frames, regions: [100, 101, 116, 117], by: 0.08, after: Self.frameStarts[0])
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: Self.frameStarts[later.early], flashes: Array(Self.aimed[..<5]))
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: Self.frameStarts[later.late], flashes: Array(Self.aimed[5...]))
            let (signal, _, why) = flashSignal(frames, start: start)
            #expect(signal?.text == later.used, "\(why)")
        }

        /// An agreed delay and a following delay are frame times less the aimed time: a frame apart they agree, two
        /// apart they do not, whatever float rounding the file's start brings; fewer than 6 agreeing keep no delay anyway.
        @Test(arguments: fileStarts)
        func anAgreedDelayAFrameFromTheFollowingDelayIsNear(start: Double) {
            let times = Self.times.map { $0 + start }
            for frame in 60..<90 {
                let aimed = Self.aimed[0] + start + 0.01
                let following = times[frame] - aimed
                for (apart, near) in [(-2, false), (-1, true), (0, true), (1, true), (2, false)] {
                    let agreed = CalibrationAnalysis.Agreement(delay: times[frame + apart] - aimed, agreeing: 10)
                    #expect(CalibrationAnalysis.agreesNear(agreed, followingDelay: following) == near, "frame \(frame), \(apart) apart")
                }
                #expect(CalibrationAnalysis.agreesNear(.init(delay: times[frame + 3] - aimed, agreeing: 5), followingDelay: following))
            }
        }

        /// The owner's aimed times, 3 s earlier: off the ticks by a different phase each flash, so following delays differ
        /// by any amount, not whole and half frames. `fainter` is the 21:25 run's, `first` the 20:54 run's.
        private static let realAimed = (fainter: FaintRoomSeries.aimed.map { $0 - 3 }, first: RoomFlashSeries.aimed.map { $0 - 3 })

        /// The fainter follower of `aFainterFollowerMoreThanHalfAFrameEarlierIsRefused`, at the real aimed times, the
        /// brightening `lead` frames of real time later: 0.3 frames later the following delays are 0.54 frames apart and
        /// pass, 0.6 frames later 0.82 apart, more than `fainterFollowerLeadFrames`, and the camera is refused.
        @Test(arguments: [(0.3, false), (0.6, true)])
        func aFainterFollowerAtRealAimedTimes(lead: Double, refused: Bool) {
            let aimed = Self.realAimed.fainter
            var frames = regions(noise: 0.0005)
            lighting(&frames, regions: [100, 101, 102, 116, 117, 118], by: 0.007, after: 0.085, flashes: aimed)
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: 0.085 + lead * CalibrationAnalysis.frameDuration, flashes: aimed)
            let (signal, refusal, why) = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: aimed)
            #expect(refusal?.kind == (refused ? .flashesAtTwoDelays : nil), "\(why)")
            #expect((signal == nil) == refused, "\(why)")
        }

        /// The regions of `regionsFollowingAFrameAfterTheEarliestFollowFirst`, at the real aimed times, the fainter 4
        /// `later` frames of real time later: 1 frame later they follow 1.00 frames after the first, within
        /// `oneFrameAtMost`, and both are kept; 1.2 frames later 1.36 frames after, and only the first 4 are.
        @Test(arguments: [(1.0, "8 of 144 regions"), (1.2, "4 of 144 regions")])
        func regionsFollowingAtRealAimedTimes(later: Double, used: String) {
            let aimed = Self.realAimed.first
            var frames = regions(noise: 0.0005)
            lighting(&frames, regions: [100, 101, 116, 117], by: 0.08, after: 0.085, flashes: aimed)
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: 0.085 + later * CalibrationAnalysis.frameDuration, flashes: aimed)
            let (signal, _, why) = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: aimed)
            #expect(signal?.text == used, "\(why)")
        }

        /// Off the ticks an agreed delay and a following delay differ by any amount: 1.2 frames apart they are near,
        /// 1.36 apart (as at the real aimed times above) they are not.
        @Test func anAgreedDelayOffTheTicksIsNearWithinOneFrameAtMost() {
            let frame = CalibrationAnalysis.frameDuration
            #expect(CalibrationAnalysis.agreesNear(.init(delay: 0.1 + 1.2 * frame, agreeing: 10), followingDelay: 0.1))
            #expect(!CalibrationAnalysis.agreesNear(.init(delay: 0.1 - 1.36 * frame, agreeing: 10), followingDelay: 0.1))
        }

        /// The review's lab: the screens light 0.02 s after each aimed time, off the ticks, the camera seeing it 0.35 s
        /// later, and the screen file showing each flash `late` s after it (a starved stream).
        private func cameraAgainstALateScreenFile(late: Double) throws -> (signal: CalibrationAnalysis.FlashSignal, aimed: [Double], screenFlashes: [Double]) {
            var random = SeededRandom(seed: 9)
            let aimed = Self.aimed.map { $0 + Double.random(in: 0..<CalibrationAnalysis.frameDuration, using: &random) }
            var frames = regions(noise: 0.0005)
            lighting(&frames, regions: [20, 21, 36, 37], by: 0.05, after: 0.37, flashes: aimed)
            let screen = aimed.map { time in Self.times.first { $0 >= time + 0.02 + late }! }
            let signal = try #require(CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: aimed).signal)
            return (signal, aimed, CalibrationAnalysis.screenFlashes([screen], aimed: aimed))
        }

        /// A screen file late by 0.1 s or more shows the flashes 0.12 s or more after their aimed times, beyond
        /// `screenFlashLatest`, so it shows none and nothing is measured against it (late by 0.1 s, with a window of
        /// 0.15 s 8 counted, and the camera agreed on 267 ms, not 350).
        @Test(arguments: [0.1, 0.2, 0.3])
        func aScreenFileShowingTheFlashesLateBeyondTheWindowCalibratesNoCamera(late: Double) throws {
            let (signal, aimed, screenFlashes) = try cameraAgainstALateScreenFile(late: late)
            #expect(screenFlashes.isEmpty, "\(screenFlashes)")
            #expect(signal.agreement(times: Self.times, aimed: aimed, screenFlashes: screenFlashes) == nil)
        }

        /// Known limit, recorded in the decisions log ("A screen file's flash counts up to 0.1 s after its aimed time", the
        /// test-devices-as-merged entry of 2026-12-04): a screen file late by less than 0.1 s less its real lag still
        /// counts, and the camera's delay is saved too short by the lateness. Late by 0.05 s the saved delay is about 0.30 s,
        /// not the true 0.35 s. This pins the limit; it does not endorse it.
        @Test func aScreenFileShowingTheFlashesSlightlyLateStillGivesACameraAShortDelay() throws {
            let (signal, aimed, screenFlashes) = try cameraAgainstALateScreenFile(late: 0.05)
            #expect(screenFlashes.count == aimed.count)
            let found = try #require(signal.agreement(times: Self.times, aimed: aimed, screenFlashes: screenFlashes))
            #expect(CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays), "\(found)")
            #expect(abs(found.delay - 0.30) < CalibrationAnalysis.frameDuration, "\(found)")
        }

        /// 4 regions brighten by 0.012 for 8 frames from the frame after 0.085 s, and at the `pulse` frames of it by 0.036
        /// more for 3 frames, alternating flash by flash: they follow the flashes at the pulse (the brightening stays up),
        /// but the flashes are timed at the brightening's rise. 3 or 4 frames apart the camera saw the flashes at two
        /// delays; at the 1st and 2nd frame the two are a frame apart at most, and it is calibrated.
        @Test(arguments: [([4], true), ([3], true), ([1, 2], false)], fileStarts)
        func flashesAgreeingAwayFromTheFollowingDelayAreRefused(pulse: (frames: [Int], refused: Bool), start: Double) {
            var frames = regions(noise: 0)
            for (index, aimed) in Self.aimed.enumerated() {
                let first = Self.times.firstIndex { $0 >= aimed + 0.085 }!
                let pulseFirst = first + pulse.frames[index % pulse.frames.count]
                for region in [20, 21, 36, 37] {
                    for frame in first..<(first + 8) { frames[frame][region] += 0.012 }
                    for frame in pulseFirst..<(pulseFirst + 3) { frames[frame][region] += 0.036 }
                }
            }
            let (signal, refusal, why) = flashSignal(frames, start: start)
            if pulse.refused {
                #expect(refusal?.kind == .flashesAtTwoDelays, "\(why)")
                #expect(why.hasPrefix("its flashes agree on +0.073 s, more than a frame from 4 of 144 regions, following the flashes at "), "\(why)")
            } else {
                #expect(signal != nil, "\(why)")
            }
        }

        /// A brightening in 4 regions after each flash that rises by less than the rise needed (0.01), drops back, then
        /// climbs to 0.014 and stays (a person moving into the light): halfway up at its first frame, it falls back only
        /// before its top, never after it, so it follows no flash.
        @Test func aRiseThatDipsAndStaysUpIsNoFlash() {
            var frames = regions(noise: 0.0005)
            for aimed in Self.aimed {
                let start = Self.times.firstIndex { $0 >= aimed + 0.15 }!
                for (step, rise) in [0.008, 0.0, 0.014].enumerated() { for region in [20, 21, 36, 37] { frames[start + step][region] += rise } }
                for (frame, time) in Self.times.enumerated() where frame >= start + 3 && time < aimed + 0.65 {
                    for region in [20, 21, 36, 37] { frames[frame][region] += 0.014 }
                }
            }
            let (_, refusal, why) = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
            #expect(refusal?.kind == .noSignal, "\(why)")
        }
    }
}

/// The span rule's hardest case, from when a camera's flashes and the screen files' were both on ticks: delays differ by
/// whole frames, plus float rounding that depends on the file's start and on the tick. Through `FlashSignal.agreement`, as the recorder calls it.
@Suite(.timeLimit(.minutes(3))) struct CameraAgreementTests {
    /// Starts of files, 0 to 12 s every 0.1 s, among them 3.0 and 3.7.
    static let starts = (0...120).map { Double($0) / 10 }

    /// What the recorder's `FlashSignal.agreement` finds for a camera file starting at `start` seeing each of ten screen
    /// flashes `late[i]` frames after the screens' tick (ticks spread over the file by the start).
    private func agreement(start: Double, late: [Int]) -> CalibrationAnalysis.Agreement? {
        let ticks = (0..<10).map { 60 + 43 * $0 + Int(start * 1000) % 37 }
        let times = (0..<700).map { start + Double($0) / 30 }
        var lumas = [Double](repeating: 0, count: times.count)
        for (tick, frames) in zip(ticks, late) { for frame in (tick + frames)..<(tick + frames + 3) { lumas[frame] = 0.2 } }
        let screens = ticks.map { start + Double($0) / 30 }
        let signal = CalibrationAnalysis.FlashSignal(lumas: lumas, regionsUsed: 1, regionsInPicture: 1, quiet: 0, needed: 0.04, followingDelay: 0)
        return signal.agreement(times: times, aimed: screens.map { $0 - 0.05 }, screenFlashes: screens)
    }

    private func split(_ low: Int, _ high: Int) -> [Int] { Array(repeating: low, count: 5) + Array(repeating: high, count: 5) }

    @Test func aSplitOverTwoAdjacentFramesAlwaysAgrees() throws {
        for start in Self.starts {
            for late in [split(2, 3), split(5, 6), split(6, 5), split(3, 2)] {
                let found = try #require(agreement(start: start, late: late))
                #expect(found.agreeing == 10, "start \(start), \(late): \(found)")
            }
        }
    }

    @Test func aSplitTwoFramesApartNeverMerges() throws {
        for start in Self.starts {
            let found = try #require(agreement(start: start, late: split(2, 4)))
            #expect(found.agreeing == 5, "start \(start): \(found)")
        }
    }

    /// The largest group spans at most two adjacent frames, so a chain of delays one frame apart is not one agreement
    /// (2, 2, 2, 2, 3, 4, 4, 4, 4, 4 frames would have agreed 10 of 10 and saved 4): the group of 6 at 3 and 4 saves 4
    /// frames; where the group at the lower frames is larger, it saves those. A frame that jumps all the way up is
    /// timed half a frame earlier (see `halfwayCrossing`), so `n` frames saves `n - 0.5`.
    @Test func theLargestGroupSpansAtMostTwoAdjacentFrames() throws {
        let frame = CalibrationAnalysis.frameDuration
        for start in Self.starts {
            for (late, agreeing, saved) in [
                ([2, 2, 2, 2, 3, 4, 4, 4, 4, 4], 6, 4), ([2, 2, 2, 2, 2, 3, 4, 4, 4, 4], 6, 2), ([2, 2, 2, 3, 3, 3, 4, 4, 4, 4], 7, 4),
            ] {
                let found = try #require(agreement(start: start, late: late))
                #expect(found.agreeing == agreeing && abs(found.delay - (Double(saved) - 0.5) * frame) < 1e-9 && !found.ambiguous,
                        "start \(start), \(late): \(found)")
            }
        }
    }

    /// Equal groups whose medians lie at the same frame are no tie, whatever float rounding says at the file's start
    /// (the Osmo's 5, 6, 5, 5, 5, 4, 5, 5, 5, 5 is 9 at 5 frames): they agree at that frame, timed half a frame earlier.
    @Test func equalGroupsAtTheSameFrameAreNeverAmbiguous() throws {
        let frame = CalibrationAnalysis.frameDuration
        for start in Self.starts {
            for (late, agreeing, at) in [
                ([2, 3, 3, 3, 3, 3, 3, 3, 3, 4], 9, 3), ([5, 6, 5, 5, 5, 4, 5, 5, 5, 5], 9, 5),
                ([2, 2, 3, 3, 3, 3, 3, 3, 4, 4], 8, 3), ([2, 2, 2, 3, 3, 3, 3, 4, 4, 4], 7, 3),
            ] {
                let found = try #require(agreement(start: start, late: late))
                #expect(found.agreeing == agreeing && abs(found.delay - (Double(at) - 0.5) * frame) < 1e-9 && !found.ambiguous,
                        "start \(start), \(late): \(found)")
                #expect(CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays), "start \(start), \(late): \(found)")
            }
        }
    }

    /// 2, 2, 2, 3, 3, 4, 4, 4 of 8 flashes found: the largest groups have 5, at 2 and at 4 frames: not 6 agreeing, refused.
    @Test func eightFlashesFoundInAChainAreRefused() throws {
        for start in Self.starts {
            let found = try #require(agreement(start: start, late: [2, 2, 2, 3, 3, 4, 4, 4]))
            #expect(found.agreeing == 5 && !CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays), "start \(start): \(found)")
        }
    }

    /// Two equally large groups at different delays (2, 2, 2, 2, 3, 3 and 3, 3, 4, 4, 4, 4 frames) are no agreement, even
    /// with 6 in each: not a value, the row says the flashes disagree, whatever the sort order.
    @Test func twoEquallyLargeGroupsAtDifferentDelaysAreNoAgreement() throws {
        for start in Self.starts {
            for late in [[2, 2, 2, 2, 3, 3, 4, 4, 4, 4], [4, 4, 4, 4, 3, 3, 2, 2, 2, 2]] {
                let found = try #require(agreement(start: start, late: late))
                #expect(found.agreeing == 6 && found.ambiguous && !CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays),
                        "start \(start), \(late): \(found)")
                let row = CalibrationResultRow(source: .camera(1, name: "Camera"), agreement: found, signals: 10, range: Calibration.pictureDelays)
                #expect(row.result == .disagree && row.keptDelay == nil)
            }
        }
    }
}
