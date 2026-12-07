import Accelerate
import Foundation
import Statistics
import Testing
@testable import RecorderLogic

@Suite struct AudioDelayTests {
    /// Speech-like noise: random bursts, the same for both inputs, `shift` samples later in `other`.
    private static func pair(shift: Int, count: Int = AudioDelay.windowSeconds * AudioDelay.sampleRate, noise: Float = 0.01)
        -> (reference: [Float], other: [Float]) {
        var generator = SeededRandom(seed: 7)
        let source = (0..<(count + 2 * AudioDelay.sampleRate)).map { index -> Float in
            let burst: Float = (index / 1600) % 3 == 0 ? 0.6 : 0.05
            return burst * Float.random(in: -1...1, using: &generator)
        }
        let offset = AudioDelay.sampleRate
        let reference = (0..<count).map { source[offset + $0] + noise * Float.random(in: -1...1, using: &generator) }
        let other = (0..<count).map { source[offset + $0 - shift] + noise * Float.random(in: -1...1, using: &generator) }
        return (reference, other)
    }

    @Test(arguments: [4400, -1200, 0, 3])
    func aKnownShiftIsRecoveredWithinAMillisecond(shift: Int) throws {
        let (reference, other) = Self.pair(shift: shift)
        let window = try #require(AudioDelay.window(reference: reference, other: other))
        #expect(abs(window.lag - Double(shift) / Double(AudioDelay.sampleRate)) < 0.001)
        #expect(window.counts)
    }

    @Test func unrelatedNoiseGivesNoClearWindowAndNoDelay() throws {
        var generator = SeededRandom(seed: 3)
        let count = AudioDelay.windowSeconds * AudioDelay.sampleRate
        let reference = (0..<count).map { _ in Float.random(in: -0.1...0.1, using: &generator) }
        let other = (0..<count).map { _ in Float.random(in: -0.1...0.1, using: &generator) }
        let window = try #require(AudioDelay.window(reference: reference, other: other))
        #expect(!window.counts)
        #expect(AudioDelay.Applied().delay == nil)
    }

    @Test func aSilentWindowIsNotMeasured() {
        let count = AudioDelay.windowSeconds * AudioDelay.sampleRate
        let (reference, _) = Self.pair(shift: 0)
        #expect(AudioDelay.window(reference: reference, other: [Float](repeating: 0, count: count)) == nil)
    }

    /// An FFT setup is made once per size for the process, and shared by every call, also from other threads.
    @Test func eachSizeHasOneFFTSetupSharedByEveryCaller() async {
        let first = AudioDelay.fftSetup(12)
        #expect(AudioDelay.fftSetup(12) === first)
        #expect(AudioDelay.fftSetup(13) !== first)
        let others = await withTaskGroup(of: AudioDelay.SharedFFT.self) { group in
            for _ in 0..<8 { group.addTask { AudioDelay.fftSetup(12) } }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(others.allSatisfy { $0 === first })
    }

    /// The vectorised cross-correlation and window give, bit for bit, what main's scalar code gave (`Scalar`):
    /// speech-like bursts against a shifted copy, unrelated noise, and a near-silent window.
    @Test func theVectorisedWindowIsTheScalarOneBitForBit() {
        let count = AudioDelay.windowSeconds * AudioDelay.sampleRate
        var generator = SeededRandom(seed: 11)
        let noise = (0..<count).map { _ in Float.random(in: -0.1...0.1, using: &generator) }
        let quiet = noise.map { $0 / 2000 }
        let (reference, other) = Self.pair(shift: 1234)
        for (a, b) in [(reference, other), (reference, noise), (noise, quiet), (other, reference)] {
            #expect(AudioDelay.crossCorrelation(a, b) == Scalar.crossCorrelation(a, b))
            #expect(AudioDelay.window(reference: a, other: b) == Scalar.window(reference: a, other: b))
        }
    }

    @Test func theAudioDelaysValuesAreData() {
        #expect(AudioDelay.windowsNeeded == 3)
        #expect(RecorderValues.audioDelayChangeWindowSeconds == 60)
        #expect(RecorderValues.audioDelayChangeWindows == 5)
        #expect(RecorderValues.audioDelayTolerance == 1.0 / 30)
    }

    /// Counted windows `lags`, 10 s apart from 10 s on; the audio delay after each.
    private func applied(_ lags: [Double], from start: AudioDelay.Applied = AudioDelay.Applied()) -> [Double?] {
        var applied = start
        return lags.enumerated().map { index, lag in
            applied.add(lag, at: Double(index + 1) * 10)
            // To a microsecond: a median of an even count averages two lags.
            return applied.delay.map { ($0 * 1e6).rounded() / 1e6 }
        }
    }

    /// The first counted window sets the audio delay, the third once more to the median if it lies more than
    /// a frame away; one frame or less changes nothing (D80).
    @Test func theFirstCountedWindowSetsTheAudioDelayAndTheThirdCorrectsIt() {
        #expect(applied([0.01, 0.5, 0.5]) == [0.01, 0.01, 0.5])
        #expect(applied([0.55, 0.52, 0.53]) == [0.55, 0.55, 0.55])
    }

    /// After the third, only the median of the latest 60 s, at least 5 counted windows, changes it, and only
    /// beyond a frame: a single stray window never does (D80).
    @Test func afterTheThirdOnlyTheMedianOfTheLatestMinuteChangesIt() {
        let lags = [0.55, 0.55, 0.55, 0.9, 0.47, 0.47, 0.47, 0.47, 0.47, 0.47]
        // From the 7th the latest 60 s hold 6 windows: their median 0.51, then 0.47.
        #expect(applied(lags) == [0.55, 0.55, 0.55, 0.55, 0.55, 0.55, 0.51, 0.47, 0.47, 0.47])
        // Fewer than 5 counted windows in the latest 60 s: no change, however far the median.
        var sparse = AudioDelay.Applied()
        for (index, lag) in [0.55, 0.55, 0.55].enumerated() { sparse.add(lag, at: Double(index + 1) * 10) }
        for (index, lag) in [0.3, 0.3, 0.3, 0.3].enumerated() { sparse.add(lag, at: 100 + Double(index) * 20) }
        #expect(sparse.delay == 0.55)
    }

    /// A carried-over audio delay holds until the file's own first counted window: within a frame it is
    /// confirmed, beyond it replaced; either way it is measured from then on (D80).
    @Test func aCarriedOverAudioDelayIsConfirmedOrReplacedByTheFirstOwnWindow() {
        var confirmed = AudioDelay.Applied(carriedOver: 0.55)
        #expect(confirmed.isCarriedOver)
        let changed = confirmed.add(0.56, at: 10)
        #expect(!changed)
        #expect(confirmed.delay == 0.55 && !confirmed.isCarriedOver)
        var replaced = AudioDelay.Applied(carriedOver: 0.55)
        let replacedChanged = replaced.add(0.47, at: 10)
        #expect(replacedChanged)
        #expect(replaced.delay == 0.47 && !replaced.isCarriedOver)
        #expect(applied([0.47, 0.6, 0.6], from: AudioDelay.Applied(carriedOver: 0.55)) == [0.47, 0.47, 0.6])
    }

    @Test func theDelayReadsLateOrEarly() {
        #expect(AudioDelay.text(0.5504) == "550 ms late")
        #expect(AudioDelay.text(-0.03) == "30 ms early")
        #expect(AudioDelay.text(0.0002) == "0 ms")
    }

    @Test func downsamplingAveragesTheChannelsAndCarriesTheRest() {
        var carry: [Float] = []
        let first = AudioDelay.downsampled([[Float](repeating: 1, count: 8), [Float](repeating: 0, count: 8)], carry: &carry)
        #expect(first == [0.5])
        #expect(carry == [0.5, 0.5])
        let second = AudioDelay.downsampled([[Float](repeating: 0.5, count: 4)], carry: &carry)
        #expect(second == [0.5])
        #expect(carry.isEmpty)
    }

    private func hindsight(_ applied: AudioDelay.Applied, fileStart: Double = 0) -> [RecordingManifest.AudioFile.Delay]? {
        applied.hindsight(fileStart: fileStart)
    }

    /// The owner's case: carried over at 533 ms, its own windows saying about 472 ms, ends with one entry.
    @Test func aCarriedOverFileEndsWithItsOwnWindowsMedian() {
        var applied = AudioDelay.Applied(carriedOver: 0.533)
        for (at, lag) in [(20.0, 0.471), (30, 0.473), (40, 0.472), (50, 0.472)] { applied.add(lag, at: at) }
        #expect(hindsight(applied, fileStart: 10) == [.init(at: 0, delay: 0.472)])
    }

    /// A false first window corrected at 3 leaves one entry.
    @Test func aFalseFirstWindowCorrectedAt3LeavesOneEntry() {
        var applied = AudioDelay.Applied()
        for (at, lag) in [(10.0, 0.9), (20, 0.5), (30, 0.5), (40, 0.5)] { applied.add(lag, at: at) }
        #expect(hindsight(applied) == [.init(at: 0, delay: 0.5)])
    }

    /// With hindsight at Stop (D80): the stretches of a file split only at the changes of the 60 s rule, each
    /// with the median of its own counted windows, the first at 0, as `recording.json` lists them. The step
    /// between, a single window, keeps its live value, the 60 s rule's median then.
    @Test func theChangesByThe60sRuleKeepTheirStretchesEachWithItsOwnMedian() throws {
        var applied = AudioDelay.Applied()
        let lags = [0.558, 0.556, 0.558, 0.560, 0.558, 0.47, 0.47, 0.47, 0.47, 0.47, 0.47]
        var ruleChanges: [Double] = []
        for (index, lag) in lags.enumerated() where applied.add(lag, at: Double(index + 1) * 10) && index >= 3 {
            ruleChanges.append(Double(index + 1) * 10)
        }
        try #require(ruleChanges.count == 2)
        #expect(hindsight(applied, fileStart: 5) == [
            .init(at: 0, delay: 0.558), .init(at: ruleChanges[0] - 5, delay: 0.514), .init(at: ruleChanges[1] - 5, delay: 0.47),
        ])
    }

    /// A stretch with fewer than 2 counted windows keeps its live value; neighbours within a frame merge.
    @Test func aStretchWithFewerThan2WindowsKeepsItsLiveValue() {
        let windows: [(at: Double, lag: Double)] = [(10, 0.5), (11, 0.5), (20, 0.65), (40, 0.4), (45, 0.4)]
        #expect(AudioDelay.Applied.stretches(windows: windows, ruleChanges: [(15, 0.5), (30, 0.6)], current: 0.4) == [
            .init(at: 0, delay: 0.5), .init(at: 15, delay: 0.6), .init(at: 30, delay: 0.4),
        ])
        #expect(AudioDelay.Applied.stretches(
            windows: [(10, 0.5), (11, 0.5), (40, 0.4), (45, 0.4)], ruleChanges: [(15, 0.5), (30, 0.6)], current: 0.4) == [
            .init(at: 0, delay: 0.5), .init(at: 15, delay: 0.6), .init(at: 30, delay: 0.4),
        ])
        #expect(AudioDelay.Applied.stretches(
            windows: [(10, 0.5), (11, 0.5), (40, 0.5), (45, 0.5)], ruleChanges: [(30, 0.6)], current: 0.5) == [.init(at: 0, delay: 0.5)])
    }

    /// Without own windows nothing changes: a carried-over file keeps its live entries, as does one never measured.
    @Test func withoutOwnWindowsThereIsNoHindsight() {
        #expect(hindsight(AudioDelay.Applied(carriedOver: 0.5)) == nil)
        #expect(hindsight(AudioDelay.Applied()) == nil)
    }
}

/// Main's scalar cross-correlation and window, before the vDSP rewrite (906c46a), as the model the rewrite matches.
private enum Scalar {
    static func window(reference: [Float], other: [Float]) -> AudioDelay.Window? {
        guard vDSP.rootMeanSquare(reference) >= 1e-5, vDSP.rootMeanSquare(other) >= 1e-5 else { return nil }
        let correlation = crossCorrelation(reference, other)
        let n = correlation.count
        let reach = min(AudioDelay.searchSeconds * AudioDelay.sampleRate, reference.count - 1)
        let lags = Array(-reach...reach)
        let magnitudes = lags.map { abs(correlation[($0 + n) % n]) }
        let best = magnitudes.indices.max { magnitudes[$0] < magnitudes[$1] }!
        let median = Statistics.median(magnitudes.map(Double.init))!
        guard median > 0 else { return nil }
        return AudioDelay.Window(lag: Double(lags[best]) / Double(AudioDelay.sampleRate), clarity: Float(Double(magnitudes[best]) / median))
    }

    static func crossCorrelation(_ a: [Float], _ b: [Float]) -> [Float] {
        let log2n = vDSP_Length(Int.bitWidth - (2 * a.count - 1).leadingZeroBitCount)
        let n = 1 << Int(log2n)
        let half = n / 2
        let fft = vDSP.FFT(log2n: log2n, radix: .radix2, ofType: DSPSplitComplex.self)!
        func spectrum(_ signal: [Float]) -> (real: [Float], imaginary: [Float]) {
            let padded = signal + [Float](repeating: 0, count: n - signal.count)
            var real = [Float](repeating: 0, count: half), imaginary = [Float](repeating: 0, count: half)
            real.withUnsafeMutableBufferPointer { re in
                imaginary.withUnsafeMutableBufferPointer { im in
                    var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                    padded.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half)) }
                    fft.forward(input: split, output: &split)
                }
            }
            return (real, imaginary)
        }
        let (ar, ai) = spectrum(a), (br, bi) = spectrum(b)
        var real = (0..<half).map { ar[$0] * br[$0] + ai[$0] * bi[$0] }
        var imaginary = (0..<half).map { ar[$0] * bi[$0] - ai[$0] * br[$0] }
        real[0] = ar[0] * br[0]
        imaginary[0] = ai[0] * bi[0]
        var result = [Float](repeating: 0, count: n)
        real.withUnsafeMutableBufferPointer { re in
            imaginary.withUnsafeMutableBufferPointer { im in
                var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                fft.inverse(input: split, output: &split)
                result.withUnsafeMutableBytes { vDSP_ztoc(&split, 1, $0.bindMemory(to: DSPComplex.self).baseAddress!, 2, vDSP_Length(half)) }
            }
        }
        return result
    }
}
