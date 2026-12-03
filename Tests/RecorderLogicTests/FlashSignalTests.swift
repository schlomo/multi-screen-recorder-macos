import Foundation
import Testing
@testable import RecorderLogic

/// A camera's flashes are found in the mean brightness of the regions that follow them, or in the whole picture; in
/// none when no part of the picture follows them (D94).
@Suite struct FlashSignalTests {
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

    private func agreement(_ signal: CalibrationAnalysis.FlashSignal) -> CalibrationAnalysis.Agreement? {
        CalibrationAnalysis.delay(
            of: CalibrationAnalysis.flashes(times: Self.times, lumas: signal.lumas, aimed: Self.aimed, needed: signal.needed), aimed: Self.aimed,
            within: CalibrationAnalysis.agreementOfFrameTimes)
    }

    /// Whether `frames` give an accepted delay, and which.
    private func accepted(_ frames: [[Double]], times: [Double] = Self.times, aimed: [Double] = Self.aimed) -> Double? {
        guard let signal = CalibrationAnalysis.flashSignal(times: times, regions: frames, aimed: aimed) else { return nil }
        let flashes = CalibrationAnalysis.flashes(times: times, lumas: signal.lumas, aimed: aimed, needed: signal.needed)
        guard let found = CalibrationAnalysis.delay(of: flashes, aimed: aimed, within: CalibrationAnalysis.agreementOfFrameTimes),
              CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays) else { return nil }
        return found.delay
    }

    /// A series of one region, as the whole-picture fixtures are, is its own whole picture and keeps their results.
    @Test func oneRegionIsTheWholePictureAsBefore() throws {
        for (times, lumas, aimed, agreeing, delay) in [
            (BrioFlashSeries.times, BrioFlashSeries.lumas, BrioFlashSeries.aimed, 7, 0.070),
            (BrioReboundSeries.times, BrioReboundSeries.lumas, BrioReboundSeries.aimed, 9, 0.073),
        ] {
            let signal = try #require(CalibrationAnalysis.flashSignal(times: times, regions: lumas.map { [$0] }, aimed: aimed))
            #expect(signal.lumas == lumas)
            #expect(signal.text == "the whole picture")
            #expect(signal.needed == CalibrationAnalysis.flashRiseNeeded)
            let flashes = CalibrationAnalysis.flashes(times: times, lumas: signal.lumas, aimed: aimed, needed: signal.needed)
            let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
            #expect(found.agreeing == agreeing && abs(found.delay - delay) < 0.001, "\(found)")
        }
    }

    /// The owner's cameras facing the room, no paper (see `RoomFlashSeries`, `QuietRoomOsmoSeries`, `FaintRoomSeries`):
    /// the regions facing the screens show all 10 flashes. In `RoomFlashSeries` the mean of all the regions kept shows
    /// too few, as the whole picture did.
    @Test(arguments: [
        ("BRIO", RoomFlashSeries.times, RoomFlashSeries.aimed, RoomFlashSeries.brio, "2 of 20 regions", 0.084, true),
        ("Osmo", RoomFlashSeries.times, RoomFlashSeries.aimed, RoomFlashSeries.osmo, "4 of 14 regions", 0.186, true),
        ("Osmo, lamp-lit", QuietRoomOsmoSeries.times, QuietRoomOsmoSeries.aimed, QuietRoomOsmoSeries.osmo, "8 of 11 regions", 0.176, false),
        ("BRIO, lamp-lit", FaintRoomSeries.times, FaintRoomSeries.aimed, FaintRoomSeries.brio, "4 of 6 regions", 0.092, false),
    ])
    func aCameraFacingTheRoomIsCalibratedByTheRegionsFacingTheScreens(
        camera: String, times: [Double], aimed: [Double], regions: [[Double]], used: String, delay: Double, wholeFails: Bool
    ) throws {
        let signal = try #require(CalibrationAnalysis.flashSignal(times: times, regions: regions, aimed: aimed))
        #expect(signal.text == used, "\(camera)")
        let flashes = CalibrationAnalysis.flashes(times: times, lumas: signal.lumas, aimed: aimed, needed: signal.needed)
        let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays), "\(camera): \(found)")
        #expect(found.agreeing == 10, "\(camera): \(found)")
        #expect(abs(found.delay - delay) < 0.001, "\(camera): \(found)")
        guard wholeFails else { return }
        let whole = CalibrationAnalysis.wholePicture(regions)
        for needed in [CalibrationAnalysis.flashRiseNeeded, CalibrationAnalysis.riseNeeded(times: times, lumas: whole, aimed: aimed)] {
            let wholeFlashes = CalibrationAnalysis.flashes(times: times, lumas: whole, aimed: aimed, needed: needed)
            let wholeFound = CalibrationAnalysis.delay(of: wholeFlashes, aimed: aimed, within: CalibrationAnalysis.agreementOfFrameTimes)
            #expect(wholeFound.map { !CalibrationAnalysis.accepts($0, within: Calibration.pictureDelays) } ?? true, "\(camera): \(String(describing: wholeFound))")
        }
    }

    /// The Osmo of the owner's 21:25 run (see `FaintRoomSeries`) rose only 3 to 4 brightness levels at each flash:
    /// refused, never a wrong delay.
    @Test func aCameraSeeingTheFlashesFaintlyIsRefused() {
        #expect(accepted(FaintRoomSeries.osmo, times: FaintRoomSeries.times, aimed: FaintRoomSeries.aimed) == nil)
    }

    /// A region where someone moves at 2 of the 10 flashes rises more there than the flash does, but not at most
    /// flashes, so it is not used.
    @Test func motionInOneRegionAtTwoFlashesIsNotUsed() throws {
        var frames = regions(noise: 0.005)
        lighting(&frames, regions: [60, 61, 76, 77], by: 0.1, after: 0.2)
        lighting(&frames, regions: [100], by: 0.4, after: 0.05, flashes: Array(Self.aimed.prefix(2)))
        let signal = try #require(CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed))
        #expect(signal.text == "4 of 144 regions")
        let found = try #require(agreement(signal))
        #expect(found.agreeing == 10, "\(found)")
        #expect(abs(found.delay - 0.2) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
    }

    /// A screen filling 2 of the 144 regions: the whole picture rises too little, those regions rise far enough.
    @Test func aFlashSeenInASmallRegionIsFoundWhereTheWholePictureMissesIt() throws {
        var frames = regions(noise: 0.005)
        lighting(&frames, regions: [70, 71], by: 0.2, after: 0.15)
        #expect(CalibrationAnalysis.flashes(times: Self.times, lumas: CalibrationAnalysis.wholePicture(frames), aimed: Self.aimed).isEmpty)
        let signal = try #require(CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed))
        #expect(signal.text == "2 of 144 regions")
        let found = try #require(agreement(signal))
        #expect(found.agreeing == 10 && abs(found.delay - 0.15) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
    }

    /// A flash too faint for any one noisy region is still clear in the mean of all: the whole picture is used.
    @Test func aFlashOnlyTheWholePictureShowsIsFoundThere() throws {
        var frames = regions(noise: 0.03)
        lighting(&frames, regions: Array(0..<144), by: 0.03, after: 0.15)
        let signal = try #require(CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed))
        #expect(signal.text == "the whole picture")
        let found = try #require(agreement(signal))
        #expect(found.agreeing >= CalibrationAnalysis.signalsNeeded && abs(found.delay - 0.15) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
    }

    @Test func noiseWithoutAFlashGivesNone() {
        #expect(CalibrationAnalysis.flashSignal(times: Self.times, regions: regions(noise: 0.02), aimed: Self.aimed) == nil)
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

    /// The BRIO's auto-exposure and a moving page make its frames between the flashes anything but quiet: its rise
    /// needed stays at the most ever needed.
    @Test(arguments: [(BrioFlashSeries.times, BrioFlashSeries.lumas, BrioFlashSeries.aimed), (BrioReboundSeries.times, BrioReboundSeries.lumas, BrioReboundSeries.aimed)])
    func aNoisySignalNeedsTheMost(times: [Double], lumas: [Double], aimed: [Double]) {
        let quiet = CalibrationAnalysis.quietRise(times: times, lumas: lumas, aimed: aimed)
        #expect(quiet * CalibrationAnalysis.flashNoiseFactor > CalibrationAnalysis.flashRiseNeeded, "\(quiet)")
        #expect(CalibrationAnalysis.riseNeeded(times: times, lumas: lumas, aimed: aimed) == 0.04)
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
        #expect(CalibrationAnalysis.flashes(times: Self.times, lumas: lumas, aimed: Self.aimed, needed: CalibrationAnalysis.flashRiseNeeded).isEmpty)
        let signal = try #require(CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed))
        #expect(signal.needed == CalibrationAnalysis.flashRiseFloor)
        let found = try #require(agreement(signal))
        #expect(found.agreeing == 10 && abs(found.delay - 0.18) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
        let detail = try #require(CalibrationAnalysis.flashDetails(times: Self.times, lumas: lumas, aimed: [2.0], needed: 0.03).first)
        #expect(detail.text.hasSuffix(", 0.030 needed"), "\(detail.text)")
    }

    @Test func noFramesFollowNoFlash() {
        #expect(CalibrationAnalysis.flashSignal(times: [], regions: [], aimed: Self.aimed) == nil)
    }
}
