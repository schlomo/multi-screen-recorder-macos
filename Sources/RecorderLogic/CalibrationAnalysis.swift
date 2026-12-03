import Accelerate

/// Finds a calibration run's flashes in a camera file's pictures and its
/// calibration tones in an audio input's sound, and the delay they agree on (D94).
/// Times are seconds on the recording's shared clock.
public enum CalibrationAnalysis {
    /// A delay needs this many signals agreeing: most of the 10 a run shows, so a chance group cannot pass.
    public static let signalsNeeded = 6
    /// Signals agree within one frame of the recording, in seconds: a camera file's frames are on its 30 fps ticks
    /// whatever the camera's own rate, and an Osmo's microphone wanders by tens of milliseconds within a run.
    public static let agreement = 1.0 / 30
    /// How far after its aimed time a signal is looked for: the Osmo's microphone comes about 0.56 s late.
    public static let longestDelay = 0.8
    /// How far before its aimed time a signal is looked for.
    public static let earliest = 0.1
    /// How closely a stretch of sound must match the calibration tone's shape, 0 to 1, to be one: a microphone
    /// hearing it matches about 0.5 to 0.7, one hearing none below 0.1.
    public static let toneMatchNeeded: Float = 0.3
    /// A camera's brightness must range at least this far (0 to 1) to show flashes at all.
    public static let minimumFlashRange = 0.04

    /// The calibration tone (D94): a sweep rising from `toneLowest` to `toneHighest` Hz in `toneLength` seconds, at
    /// `toneLevel` of full scale, with soft edges of `toneEdge` seconds so the speaker does not crackle.
    public static let toneLength = 0.12
    public static let toneLowest = 600.0
    public static let toneHighest = 2_400.0
    public static let toneLevel = 0.3
    public static let toneEdge = 0.005

    /// The calibration tone's samples at `sampleRate`: what the speaker plays and what a microphone's sound is matched against.
    public static func tone(sampleRate: Double) -> [Float] {
        let count = Int(toneLength * sampleRate)
        let sweepRate = (toneHighest - toneLowest) / toneLength
        return (0..<count).map { index in
            let time = Double(index) / sampleRate
            let edge = min(1, time / toneEdge, (toneLength - time) / toneEdge)
            let envelope = 0.5 - 0.5 * cos(Double.pi * edge)
            return Float(toneLevel * envelope * sin(2 * Double.pi * (toneLowest * time + sweepRate * time * time / 2)))
        }
    }

    /// The time of each frame whose brightness rose by at least half the series' range, a range of at least
    /// `minimumRange` (0 to 1); a camera that does not see a screen has none.
    public static func flashes(times: [Double], lumas: [Double], minimumRange: Double = minimumFlashRange) -> [Double] {
        guard let low = lumas.min(), let high = lumas.max(), high - low >= minimumRange else { return [] }
        return lumas.indices.dropFirst().filter { lumas[$0] - lumas[$0 - 1] >= (high - low) / 2 }.map { times[$0] }
    }

    /// What was looked for at one aimed time and what was found, for `--debug`.
    public struct SignalDetail: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case flash, tone }
        public var kind: Kind
        public var aimed: Double
        /// Where the signal was found; nil when none.
        public var found: Double?
        /// A flash: the largest brightness rise (0 to 1) in the search window; a tone: the best match (0 to 1).
        public var measure: Double

        public init(kind: Kind, aimed: Double, found: Double?, measure: Double) {
            self.kind = kind
            self.aimed = aimed
            self.found = found
            self.measure = measure
        }

        /// One line: `flash at 2.000 s: found at 2.185 s (+0.185 s), brightness rise 0.60`, or `not found`.
        public var text: String {
            let what = kind == .flash ? "flash" : "tone"
            let measured = kind == .flash ? "brightness rise" : "match"
            let seen = found.map { String(format: "found at %.3f s (%+.3f s)", $0, $0 - aimed) }
            return String(format: "%@ at %.3f s: %@, %@ %.2f", what, aimed, seen ?? "not found", measured, measure)
        }
    }

    /// For each aimed flash, where the camera's frames show it and the largest brightness rise in its search window.
    public static func flashDetails(
        times: [Double], lumas: [Double], aimed: [Double], minimumRange: Double = minimumFlashRange
    ) -> [SignalDetail] {
        let found = flashes(times: times, lumas: lumas, minimumRange: minimumRange)
        return aimed.map { time in
            let window = lumas.indices.dropFirst().filter { times[$0] >= time - earliest && times[$0] <= time + longestDelay }
            return SignalDetail(
                kind: .flash, aimed: time,
                found: found.filter { $0 >= time - earliest && $0 <= time + longestDelay }.min(),
                measure: window.map { lumas[$0] - lumas[$0 - 1] }.max() ?? 0)
        }
    }

    /// For each aimed flash, the earliest frame any screen file shows it in, within the search window after it: the
    /// screens flash at once. `screens` are each screen file's flashes; a flash no screen shows has none.
    public static func screenFlashes(_ screens: [[Double]], aimed: [Double]) -> [Double] {
        aimed.compactMap { time in screens.joined().filter { $0 >= time - earliest && $0 <= time + longestDelay }.min() }
    }

    /// For each aimed time, where the calibration tone starts in the sound shortly after it: the best match of the
    /// tone's shape, when it matches at least `toneMatchNeeded`. A cough, a key press or an echo has another shape.
    public static func tones(samples: [Float], start: Double, sampleRate: Double, aimed: [Double]) -> [Double] {
        toneDetails(samples: samples, start: start, sampleRate: sampleRate, aimed: aimed).compactMap(\.found)
    }

    /// `tones` with, for each aimed time, the best match found, also when it is too weak to be the tone.
    public static func toneDetails(samples: [Float], start: Double, sampleRate: Double, aimed: [Double]) -> [SignalDetail] {
        let tone = tone(sampleRate: sampleRate)
        let toneEnergy = tone.reduce(0.0) { $0 + Double($1) * Double($1) }
        return aimed.map { time in
            let first = max(0, Int(((time - earliest - start) * sampleRate).rounded()))
            let end = min(samples.count, Int(((time + longestDelay - start) * sampleRate).rounded()) + tone.count)
            guard end - first > tone.count else { return SignalDetail(kind: .tone, aimed: time, found: nil, measure: 0) }
            let window = Array(samples[first..<end])
            let lags = window.count - tone.count + 1
            var products = [Float](repeating: 0, count: lags)
            vDSP_conv(window, 1, tone, 1, &products, 1, vDSP_Length(lags), vDSP_Length(tone.count))
            // In Double: a Float running sum keeps a residue of a loud sound that passed, which would make a quiet
            // stretch's match meaningless.
            let squares = window.map { Double($0) * Double($0) }
            var energy = squares[0..<tone.count].reduce(0, +)
            var best: (lag: Int, match: Float) = (0, 0)
            for lag in 0..<lags {
                if lag > 0 { energy += squares[lag + tone.count - 1] - squares[lag - 1] }
                guard energy > 1e-12 else { continue }
                let match = Float(Double(products[lag]) / (toneEnergy * energy).squareRoot())
                if match > best.match, match <= 1.001 { best = (lag, match) }
            }
            let isTone = best.match >= toneMatchNeeded
            return SignalDetail(
                kind: .tone, aimed: time, found: isTone ? start + Double(first + best.lag) / sampleRate : nil, measure: Double(best.match))
        }
    }

    /// The delay most signals agree on: the median of the largest group within `agreement` of each other, with how
    /// many are in it.
    public struct Agreement: Equatable, Sendable {
        public var delay: Double
        public var agreeing: Int

        public init(delay: Double, agreeing: Int) {
            self.delay = delay
            self.agreeing = agreeing
        }
    }

    /// Each signal paired with the aimed time it follows within the search window; the largest group within half of
    /// `agreement` around one of them, nil without signals.
    public static func delay(of signals: [Double], aimed: [Double]) -> Agreement? {
        let delays = aimed.compactMap { time in
            signals.map { $0 - time }.filter { $0 >= -earliest && $0 <= longestDelay }.min()
        }.sorted()
        let groups = delays.map { center in delays.filter { abs($0 - center) <= agreement / 2 } }
        guard let group = groups.max(by: { $0.count < $1.count }) else { return nil }
        return Agreement(delay: group[group.count / 2], agreeing: group.count)
    }

    /// Whether a value is kept: `signalsNeeded` agreeing, its delay within `range`.
    public static func accepts(_ agreed: Agreement, within range: ClosedRange<Double>) -> Bool {
        agreed.agreeing >= signalsNeeded && range.contains(agreed.delay)
    }
}
