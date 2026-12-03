import Foundation
import Testing
@testable import RecorderLogic

/// A camera's flashes are found in the mean brightness of the regions that rise at most flashes, else in the whole
/// picture (D94).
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

    /// A series of one region, as the whole-picture fixtures are, is its own whole picture and keeps their results.
    @Test func oneRegionIsTheWholePictureAsBefore() throws {
        for (times, lumas, aimed, agreeing, delay) in [
            (BrioFlashSeries.times, BrioFlashSeries.lumas, BrioFlashSeries.aimed, 7, 0.070),
            (BrioReboundSeries.times, BrioReboundSeries.lumas, BrioReboundSeries.aimed, 9, 0.073),
        ] {
            let signal = CalibrationAnalysis.flashSignal(times: times, regions: lumas.map { [$0] }, aimed: aimed)
            #expect(signal.lumas == lumas)
            #expect(signal.text == "the whole picture")
            #expect(signal.needed == CalibrationAnalysis.flashRiseNeeded)
            let flashes = CalibrationAnalysis.flashes(times: times, lumas: signal.lumas, aimed: aimed, needed: signal.needed)
            let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
            #expect(found.agreeing == agreeing && abs(found.delay - delay) < 0.001, "\(found)")
        }
    }

    /// The owner's BRIO and Osmo facing the room, no paper: the whole picture rose 0.02 to 0.04 at each flash, too
    /// little, the regions facing the screens 0.12 to 0.29; the Osmo's regions where the owner moves rose up to 0.36
    /// between the flashes. The Osmo in a lamp-lit room, 2026-12-03 21:14: its best regions rose only about 0.02, but
    /// were still between the flashes, so a rise of 0.01 is a flash there; the whole picture rose about 0.01.
    @Test(arguments: [
        ("BRIO", RoomFlashSeries.times, RoomFlashSeries.aimed, RoomFlashSeries.brio, "6 of 12 regions", 0.084),
        ("Osmo", RoomFlashSeries.times, RoomFlashSeries.aimed, RoomFlashSeries.osmo, "5 of 21 regions", 0.186),
        ("Osmo, lamp-lit", QuietRoomOsmoSeries.times, QuietRoomOsmoSeries.aimed, QuietRoomOsmoSeries.osmo, "9 of 11 regions", 0.176),
    ])
    func aCameraFacingTheRoomIsCalibratedByTheRegionsFacingTheScreens(
        camera: String, times: [Double], aimed: [Double], regions: [[Double]], used: String, delay: Double
    ) throws {
        let signal = CalibrationAnalysis.flashSignal(times: times, regions: regions, aimed: aimed)
        #expect(signal.text == used, "\(camera)")
        let flashes = CalibrationAnalysis.flashes(times: times, lumas: signal.lumas, aimed: aimed, needed: signal.needed)
        let found = try #require(CalibrationAnalysis.delay(of: flashes, aimed: aimed, within: CalibrationAnalysis.agreementOfFrameTimes))
        #expect(CalibrationAnalysis.accepts(found, within: Calibration.pictureDelays), "\(camera): \(found)")
        #expect(found.agreeing == 10, "\(camera): \(found)")
        #expect(abs(found.delay - delay) < 0.001, "\(camera): \(found)")
    }

    /// A region where someone moves at 2 of the 10 flashes rises more there than the flash does, but not at most
    /// flashes, so it is not used.
    @Test func motionInOneRegionAtTwoFlashesIsNotUsed() throws {
        var frames = regions(noise: 0.005)
        lighting(&frames, regions: [60, 61, 76, 77], by: 0.1, after: 0.2)
        lighting(&frames, regions: [100], by: 0.4, after: 0.05, flashes: Array(Self.aimed.prefix(2)))
        let signal = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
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
        let signal = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
        #expect(signal.text == "2 of 144 regions")
        let found = try #require(agreement(signal))
        #expect(found.agreeing == 10 && abs(found.delay - 0.15) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
    }

    /// Noise in every region is no flash; regions noisier than the rest, as where a person keeps moving, give no
    /// delay either.
    @Test func noiseWithoutAFlashGivesNone() {
        let still = CalibrationAnalysis.flashSignal(times: Self.times, regions: regions(noise: 0.02), aimed: Self.aimed)
        #expect(CalibrationAnalysis.flashes(times: Self.times, lumas: still.lumas, aimed: Self.aimed, needed: still.needed).isEmpty)
        var frames = regions(noise: 0.02)
        var random = SeededRandom(seed: 67)
        for frame in frames.indices {
            for region in [30, 31, 46] { frames[frame][region] += Double.random(in: -0.1...0.1, using: &random) }
        }
        let moving = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
        #expect(agreement(moving).map { !CalibrationAnalysis.accepts($0, within: Calibration.pictureDelays) } ?? true)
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
        let signal = CalibrationAnalysis.flashSignal(times: Self.times, regions: frames, aimed: Self.aimed)
        #expect(signal.needed == CalibrationAnalysis.flashRiseFloor)
        let found = try #require(agreement(signal))
        #expect(found.agreeing == 10 && abs(found.delay - 0.18) < CalibrationAnalysis.agreementOfFrameTimes, "\(found)")
        let detail = try #require(CalibrationAnalysis.flashDetails(times: Self.times, lumas: lumas, aimed: [2.0], needed: 0.03).first)
        #expect(detail.text.hasSuffix(", 0.030 needed"), "\(detail.text)")
    }

    @Test func noFramesAreTheWholePicture() {
        let signal = CalibrationAnalysis.flashSignal(times: [], regions: [], aimed: Self.aimed)
        #expect(signal.lumas.isEmpty && signal.text == "the whole picture")
    }
}
