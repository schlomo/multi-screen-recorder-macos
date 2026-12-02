import Testing
@testable import RecorderLogic

@Suite struct CalibrationAnalysisTests {
    static let aimed = [2.0, 3.5, 5.0, 6.5, 8.0]

    /// A camera's frames at 30 fps, bright from 0.185 s after each aimed time for 0.1 s.
    private func cameraSeeing(delay: Double, contrast: Double) -> (times: [Double], lumas: [Double]) {
        let times = (0..<300).map { Double($0) / 30 }
        let lumas = times.map { time in
            Self.aimed.contains { time >= $0 + delay && time < $0 + delay + 0.1 } ? 0.2 + contrast : 0.2
        }
        return (times, lumas)
    }

    @Test func aCameraSeeingTheFlashesHasItsPictureDelayWithinAFrame() throws {
        let (times, lumas) = cameraSeeing(delay: 0.185, contrast: 0.6)
        let flashes = CalibrationAnalysis.flashes(times: times, lumas: lumas)
        #expect(flashes.count == 5)
        let delay = try #require(CalibrationAnalysis.delay(of: flashes, aimed: Self.aimed))
        #expect(abs(delay - 0.185) < 1.0 / 30)
    }

    @Test func aCameraNotSeeingTheFlashesHasNone() {
        let (times, lumas) = cameraSeeing(delay: 0.185, contrast: 0.01)
        #expect(CalibrationAnalysis.flashes(times: times, lumas: lumas).isEmpty)
    }

    @Test func fewerThanThreeAgreeingSignalsGiveNoDelay() {
        #expect(CalibrationAnalysis.delay(of: [2.2, 3.7], aimed: Self.aimed) == nil)
        #expect(CalibrationAnalysis.delay(of: [2.2, 3.9, 5.5, 6.6], aimed: Self.aimed) == nil)
    }

    @Test func anOutlierDoesNotMoveTheDelay() throws {
        let delay = try #require(CalibrationAnalysis.delay(of: [2.2, 3.7, 5.2, 6.5, 8.6], aimed: Self.aimed))
        #expect(abs(delay - 0.2) < 1e-9)
    }

    /// A microphone's sound at 48 kHz: faint noise, each calibration tone 0.558 s after its aimed time, its echo 20 ms later.
    @Test func aMicrophoneHearingTheCalibrationTonesHasItsAudioInputDelayAndTheEchoIsIgnored() throws {
        let rate = 48_000.0
        var generator = SystemRandomNumberGenerator()
        var samples = (0..<Int(10 * rate)).map { _ in Float.random(in: -0.005...0.005, using: &generator) }
        for time in Self.aimed {
            for (offset, level) in [(0.558, Float(0.5)), (0.578, Float(0.3))] {
                let first = Int((time + offset - 0.5) * rate)
                for index in first..<first + 480 { samples[index] += level * (index % 2 == 0 ? 1 : -1) }
            }
        }
        let tones = CalibrationAnalysis.tones(samples: samples, start: 0.5, sampleRate: rate, aimed: Self.aimed)
        #expect(tones.count == 5)
        let delay = try #require(CalibrationAnalysis.delay(of: tones, aimed: Self.aimed))
        #expect(abs(delay - 0.558) < 0.002)
    }

    @Test func aMicrophoneHearingOnlyNoiseHasNoCalibrationTones() {
        var generator = SystemRandomNumberGenerator()
        let samples = (0..<480_000).map { _ in Float.random(in: -0.1...0.1, using: &generator) }
        #expect(CalibrationAnalysis.tones(samples: samples, start: 0, sampleRate: 48_000, aimed: Self.aimed).isEmpty)
    }
}
