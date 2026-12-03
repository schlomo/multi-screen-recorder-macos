import Accelerate

/// Finds a calibration run's flashes in a camera file's pictures and its
/// calibration tones in an audio input's sound, and the delay they agree on (D94).
/// Times are seconds on the recording's shared clock.
public enum CalibrationAnalysis {
    /// A delay needs this many signals agreeing: most of the 10 a run shows, so a chance group cannot pass.
    public static let signalsNeeded = 6
    /// Signals timed by a file's frames agree within one frame of the recording either way of their group's center, in
    /// seconds: a camera file's or a screen file's frames are on the recording's ticks whatever the camera's own rate
    /// while the aimed times are not, so one delay is found up to a frame early or late. For a camera's flashes and for
    /// the system audio, measured against the screen files' flashes.
    public static let agreementOfFrameTimes = 1.0 / Double(RecorderValues.framesPerSecond)
    /// Calibration tones found in a microphone's sound are timed to the sample: they agree within half a frame of the
    /// recording either way of their group's center, in seconds.
    public static let agreementOfSampleTimes = 0.5 / Double(RecorderValues.framesPerSecond)
    /// How far after its aimed time a signal is looked for: the Osmo's microphone comes about 0.56 s late.
    public static let longestDelay = 0.8
    /// How far before its aimed time a signal is looked for.
    public static let earliest = 0.1
    /// How far before its aimed time a flash is looked for: a camera cannot see a flash before the screens show it,
    /// which they do within one frame of the recording's tick grid (the screen files' frame) of the aimed time.
    public static let flashEarliest = 1.0 / Double(RecorderValues.framesPerSecond)
    /// How closely a stretch of sound must match the calibration tone's shape, 0 to 1, to be one: a microphone
    /// hearing it matches about 0.5 to 0.7, one hearing none below 0.1.
    public static let toneMatchNeeded: Float = 0.3
    /// A flash makes a brightness (0 to 1) rise at least as far as its rise needed, and its top is at least as far above
    /// the brightness before the search window ... A screen file's rise needed, and the most a camera's ever is: the
    /// BRIO's auto-exposure and a moving page make its frames between the flashes anything but quiet. A restless
    /// signal is no risk under this cap: a camera's brightness is only used when it follows the flashes (`follows`).
    public static let flashRiseNeeded = 0.04
    /// The least a camera's rise needed is, however still its picture: a step of a few brightness levels. Also the
    /// least rise `follows` counts.
    public static let flashRiseFloor = 0.01
    /// A camera's rise needed is this many times its quiet rise, so the rises between the flashes are no flash.
    public static let flashNoiseFactor = 4.0
    /// The quiet rise is this percentile of the rises between the flashes: a rare jump still counts as noise.
    public static let quietRisePercentile = 0.99
    /// ... within this many frames: a camera's auto-exposure spreads a flash over 2 to 3 frames, a drift is slower.
    public static let flashRiseFrames = 3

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

    /// One flash as a camera's frames show it: brightness (0 to 1) rising from `baseline`, the frame before the rise,
    /// to `top` over `frames` frames; `before` is the brightness just before the search window; `needed` the rise
    /// needed; `found` is the time of the first frame at least halfway up, nil when the rise is no flash.
    public struct FlashRise: Equatable, Sendable {
        public var baseline: Double
        public var top: Double
        public var frames: Int
        public var before: Double
        public var needed: Double
        public var found: Double?
    }

    /// The first rise in `aimed`'s search window that is a flash, else the largest. A flash rises at least
    /// `needed` within `flashRiseFrames` frames, to a top at least `needed` above the brightness just
    /// before the search window (the frame at or before `aimed - flashEarliest`, the first frame when none is): a camera's auto-exposure can dip after
    /// a flash and rebound as far, but only climbs back to where it was. Its time is the first frame at least halfway up
    /// (a one-frame jump is its own frame); nil when the window holds no frame. A slow drift (auto-exposure) rises less
    /// in that time; a chance rise (a page moving) is outvoted, as `signalsNeeded` flashes must agree on one delay.
    public static func flashRise(times: [Double], lumas: [Double], aimed: Double, needed: Double = flashRiseNeeded) -> FlashRise? {
        let before = lumas.isEmpty ? 0 : lumas[times.lastIndex { $0 <= aimed - flashEarliest } ?? 0]
        func isFlash(_ rise: (baseline: Int, frames: Int, rise: Double)) -> Bool {
            rise.rise >= needed && lumas[rise.baseline + rise.frames] - before >= needed
        }
        var largest: (baseline: Int, frames: Int, rise: Double)?
        var first: (baseline: Int, frames: Int, rise: Double)?
        for frame in lumas.indices.dropFirst() where times[frame] >= aimed - flashEarliest && times[frame] <= aimed + longestDelay {
            var fromHere: (baseline: Int, frames: Int, rise: Double)?
            for frames in 1...flashRiseFrames where frame - 1 + frames < lumas.count {
                let rise = lumas[frame - 1 + frames] - lumas[frame - 1]
                if fromHere == nil || rise > fromHere!.rise { fromHere = (frame - 1, frames, rise) }
            }
            guard let fromHere else { continue }
            if largest == nil || fromHere.rise > largest!.rise { largest = fromHere }
            if isFlash(fromHere) {
                first = fromHere
                break
            }
        }
        guard var best = first ?? largest else { return nil }
        // The rise starts at the last frame before it: flat frames ahead of it are no part of it, and it goes on as far
        // as it climbs within `flashRiseFrames` frames from there.
        while best.frames > 1, lumas[best.baseline + 1] <= lumas[best.baseline] {
            best = (best.baseline + 1, best.frames - 1, lumas[best.baseline + best.frames] - lumas[best.baseline + 1])
        }
        for frames in best.frames...flashRiseFrames where best.baseline + frames < lumas.count {
            let rise = lumas[best.baseline + frames] - lumas[best.baseline]
            if rise > best.rise { best = (best.baseline, frames, rise) }
        }
        let baseline = lumas[best.baseline]
        let halfway = baseline + best.rise / 2
        let found = isFlash(best) ? (best.baseline + 1...best.baseline + best.frames).first { lumas[$0] >= halfway } : nil
        return FlashRise(
            baseline: baseline, top: baseline + best.rise, frames: best.frames, before: before, needed: needed, found: found.map { times[$0] })
    }

    /// The time of each aimed flash's frame (see `flashRise`); a camera that does not see a screen has none.
    public static func flashes(times: [Double], lumas: [Double], aimed: [Double], needed: Double = flashRiseNeeded) -> [Double] {
        aimed.compactMap { flashRise(times: times, lumas: lumas, aimed: $0, needed: needed)?.found }
    }

    /// The `quietRisePercentile` of the rises within `flashRiseFrames` frames (as `flashRise` measures them) that lie
    /// outside every search window, 0 without any.
    public static func quietRise(times: [Double], lumas: [Double], aimed: [Double]) -> Double {
        let isQuiet = times.map { time in !aimed.contains { time >= $0 - flashEarliest && time <= $0 + longestDelay } }
        let rises = lumas.indices.dropLast(flashRiseFrames).filter { isQuiet[$0...$0 + flashRiseFrames].allSatisfy(\.self) }
            .map { frame in (1...flashRiseFrames).map { lumas[frame + $0] - lumas[frame] }.max()! }.sorted()
        guard !rises.isEmpty else { return 0 }
        return max(0, rises[Int(quietRisePercentile * Double(rises.count - 1))])
    }

    /// The rise a flash needs in a camera's brightness: `flashNoiseFactor` times its quiet rise, from `flashRiseFloor`
    /// to `flashRiseNeeded`.
    public static func riseNeeded(times: [Double], lumas: [Double], aimed: [Double]) -> Double {
        riseNeeded(quiet: quietRise(times: times, lumas: lumas, aimed: aimed))
    }

    static func riseNeeded(quiet: Double) -> Double { min(flashRiseNeeded, max(flashRiseFloor, flashNoiseFactor * quiet)) }

    /// What was looked for at one aimed time and what was found, for `--debug`.
    public struct SignalDetail: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case flash, tone }
        public var kind: Kind
        public var aimed: Double
        /// Where the signal was found; nil when none.
        public var found: Double?
        /// A flash: the brightness rise (0 to 1) taken for it, see `flashRise`; a tone: the best match (0 to 1).
        public var measure: Double
        /// A flash: that rise's baseline, top and frames; nil without a frame in the search window.
        public var rise: FlashRise?

        public init(kind: Kind, aimed: Double, found: Double?, measure: Double, rise: FlashRise? = nil) {
            self.kind = kind
            self.aimed = aimed
            self.found = found
            self.measure = measure
            self.rise = rise
        }

        /// One line: `flash at 2.000 s: found at 2.185 s (+0.185 s), brightness rise 0.60 from 0.20 to 0.80 in 1 frame`;
        /// a flash not found says why: `not found, brightness rise 0.01 from 0.20 to 0.21 in 1 frame, 0.040 needed`,
        /// `not found, brightness rise 0.05 from 0.15 to 0.20 in 2 frames, a top 0.040 above 0.20 needed` (a rebound),
        /// or `not found, no frame in the search window`.
        public var text: String {
            let seen = found.map { String(format: "found at %.3f s (%+.3f s)", $0, $0 - aimed) } ?? "not found"
            guard kind == .flash else { return String(format: "tone at %.3f s: %@, match %.2f", aimed, seen, measure) }
            guard let rise else { return String(format: "flash at %.3f s: %@, no frame in the search window", aimed, seen) }
            let shape = String(
                format: "brightness rise %.2f from %.2f to %.2f in %d frame%@", measure, rise.baseline, rise.top, rise.frames, rise.frames == 1 ? "" : "s")
            let needed =
                if found != nil { "" }
                else if measure < rise.needed { String(format: ", %.3f needed", rise.needed) }
                else { String(format: ", a top %.3f above %.2f needed", rise.needed, rise.before) }
            return String(format: "flash at %.3f s: %@, %@%@", aimed, seen, shape, needed)
        }
    }

    /// For each aimed flash, where the camera's frames show it and the brightness rise taken for it (see `flashRise`).
    public static func flashDetails(times: [Double], lumas: [Double], aimed: [Double], needed: Double = flashRiseNeeded) -> [SignalDetail] {
        aimed.map { time in
            let rise = flashRise(times: times, lumas: lumas, aimed: time, needed: needed)
            return SignalDetail(
                kind: .flash, aimed: time, found: rise?.found, measure: rise.map { $0.top - $0.baseline } ?? 0, rise: rise)
        }
    }

    /// A camera file's picture is read as a grid of this many regions across and down, numbered row by row from the
    /// top left: a screen seen in a corner rises far within its regions, though little in the whole picture.
    public static let regionColumns = 16
    public static let regionRows = 9
    /// The regions kept are those at least this share as clear as the clearest (see `FlashSignal.clarity`): the
    /// regions facing a screen rise alike, a region seeing only a reflection of it far less.
    public static let regionClarityShare = 0.5

    /// The brightness per frame (0 to 1) a camera's flashes are found in: the mean of `regionsUsed` of the picture's
    /// `regionsInPicture` regions, with its quiet rise and the rise a flash needs in it (see `riseNeeded`).
    public struct FlashSignal: Equatable, Sendable {
        public var lumas: [Double]
        public var regionsUsed: Int
        public var regionsInPicture: Int
        public var quiet: Double
        public var needed: Double

        init(lumas: [Double], regionsUsed: Int, regionsInPicture: Int, times: [Double], aimed: [Double]) {
            self.lumas = lumas
            self.regionsUsed = regionsUsed
            self.regionsInPicture = regionsInPicture
            quiet = CalibrationAnalysis.quietRise(times: times, lumas: lumas, aimed: aimed)
            needed = CalibrationAnalysis.riseNeeded(quiet: quiet)
        }

        /// Its median rise at the aimed flashes over its rise needed: how clearly it shows them.
        func clarity(times: [Double], aimed: [Double]) -> Double {
            let rises = aimed.compactMap { flashRise(times: times, lumas: lumas, aimed: $0, needed: needed).map { $0.top - $0.baseline } }.sorted()
            guard !rises.isEmpty else { return 0 }
            return (rises[(rises.count - 1) / 2] + rises[rises.count / 2]) / 2 / needed
        }

        /// `6 of 144 regions`, or `the whole picture` when it is the mean of all.
        public var text: String { regionsUsed == regionsInPicture ? "the whole picture" : "\(regionsUsed) of \(regionsInPicture) regions" }
    }

    /// Each frame's mean brightness over all its regions.
    public static func wholePicture(_ frames: [[Double]]) -> [Double] {
        frames.map { $0.reduce(0, +) / Double(max($0.count, 1)) }
    }

    /// For each delay `follows` tries, one frame of the recording apart from `-flashEarliest` to `longestDelay`, and
    /// each aimed flash: the frame just before its search window and the frame at or before the aimed time plus that delay.
    static func flashFrames(times: [Double], aimed: [Double]) -> [[(before: Int, at: Int)]] {
        stride(from: -flashEarliest, through: longestDelay, by: 1 / Double(RecorderValues.framesPerSecond)).map { delay in
            aimed.compactMap { time in
                guard let at = times.lastIndex(where: { $0 <= time + delay }), at + 1 < times.count else { return nil }
                return (times.lastIndex { $0 <= time - flashEarliest } ?? 0, at)
            }
        }
    }

    /// Whether a brightness follows the flashes: at one delay (`frames`, see `flashFrames`), at least `signalsNeeded`
    /// of them rise at least its quiet rise (`flashRiseFloor` at least) within `flashRiseFrames` frames from the frame at
    /// that delay, to a top as far above the frame before the search window, with no frame between them as far below
    /// it. Movement or flicker rises as far at any delay as at the flashes, so it follows none; an auto-exposure's
    /// rebound climbs out of a dip after the flash.
    static func follows(_ signal: FlashSignal, frames: [[(before: Int, at: Int)]]) -> Bool {
        let lumas = signal.lumas
        let rise = max(flashRiseFloor, signal.quiet)
        return frames.contains { flashes in
            flashes.count { flash in
                let before = lumas[flash.before]
                let top = lumas[(flash.at + 1)...min(flash.at + flashRiseFrames, lumas.count - 1)].max()!
                let lowest = flash.before <= flash.at ? lumas[flash.before...flash.at].min()! : lumas[flash.at]
                return top - lumas[flash.at] >= rise && top - before >= rise && before - lowest <= rise
            } >= signalsNeeded
        }
    }

    /// The signal a camera's flashes are found in, from each frame's regions (each frame the same regions): of the
    /// regions that follow the flashes (see `follows`), the mean of those at least `regionClarityShare` as clear as
    /// the clearest, or the whole picture when it follows them and shows them at least as clearly; nil when neither
    /// follows them, so the camera saw no flash.
    public static func flashSignal(times: [Double], regions frames: [[Double]], aimed: [Double]) -> FlashSignal? {
        let regionCount = frames.first?.count ?? 0
        let flashFrames = flashFrames(times: times, aimed: aimed)
        func following(_ lumas: [Double], regionsUsed: Int) -> FlashSignal? {
            let signal = FlashSignal(lumas: lumas, regionsUsed: regionsUsed, regionsInPicture: regionCount, times: times, aimed: aimed)
            return follows(signal, frames: flashFrames) ? signal : nil
        }
        let whole = following(wholePicture(frames), regionsUsed: regionCount)
        let scores = (0..<regionCount).compactMap { region in
            following(frames.map { $0[region] }, regionsUsed: 1).map { (region, $0.clarity(times: times, aimed: aimed)) }
        }
        guard let clearest = scores.map(\.1).max() else { return whole }
        let chosen = scores.filter { $0.1 >= regionClarityShare * clearest }.map(\.0)
        guard chosen.count < regionCount,
              let regions = following(frames.map { frame in chosen.reduce(0) { $0 + frame[$1] } / Double(chosen.count) }, regionsUsed: chosen.count)
        else { return whole }
        guard let whole else { return regions }
        return regions.clarity(times: times, aimed: aimed) >= whole.clarity(times: times, aimed: aimed) ? regions : whole
    }

    /// For each aimed flash, the earliest frame any screen file shows it in, within the search window after it: the
    /// screens flash at once. `screens` are each screen file's flashes; a flash no screen shows has none.
    public static func screenFlashes(_ screens: [[Double]], aimed: [Double]) -> [Double] {
        aimed.compactMap { time in screens.joined().filter { $0 >= time - flashEarliest && $0 <= time + longestDelay }.min() }
    }

    /// For each aimed time, where the calibration tone starts in the sound shortly after it: the best match of the
    /// tone's shape, when it matches at least `toneMatchNeeded`. A cough, a key press or an echo has another shape.
    public static func tones(samples: [Float], start: Double, sampleRate: Double, aimed: [Double]) -> [Double] {
        toneDetails(samples: samples, start: start, sampleRate: sampleRate, aimed: aimed).compactMap(\.found)
    }

    /// `tones` with, for each aimed time, the best match found, also when it is too weak to be the tone. `samples`
    /// begin at `firstSample` of the sound that begins at `start`: a sound read from a later sample on finds the same.
    public static func toneDetails(
        samples: [Float], firstSample: Int = 0, start: Double, sampleRate: Double, aimed: [Double]
    ) -> [SignalDetail] {
        let tone = tone(sampleRate: sampleRate)
        let toneEnergy = tone.reduce(0.0) { $0 + Double($1) * Double($1) }
        return aimed.map { time in
            let first = max(firstSample, Int(((time - earliest - start) * sampleRate).rounded()))
            let end = min(firstSample + samples.count, Int(((time + longestDelay - start) * sampleRate).rounded()) + tone.count)
            guard end - first > tone.count else { return SignalDetail(kind: .tone, aimed: time, found: nil, measure: 0) }
            let window = Array(samples[(first - firstSample)..<(end - firstSample)])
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

    /// The delay most signals agree on: the median of the largest group within an agreement window
    /// (`agreementOfFrameTimes`, `agreementOfSampleTimes`) either way of one of them, with how many are in it.
    public struct Agreement: Equatable, Sendable {
        public var delay: Double
        public var agreeing: Int

        public init(delay: Double, agreeing: Int) {
            self.delay = delay
            self.agreeing = agreeing
        }
    }

    /// Each signal paired with the aimed time it follows within the search window; the largest group within
    /// `agreement` either way of one of them, nil without signals. The caller picks `agreement` by what times its
    /// signals: `agreementOfFrameTimes` or `agreementOfSampleTimes`.
    public static func delay(of signals: [Double], aimed: [Double], within agreement: Double) -> Agreement? {
        let delays = aimed.compactMap { time in
            signals.map { $0 - time }.filter { $0 >= -earliest && $0 <= longestDelay }.min()
        }.sorted()
        let groups = delays.map { center in delays.filter { abs($0 - center) <= agreement } }
        guard let group = groups.max(by: { $0.count < $1.count }) else { return nil }
        return Agreement(delay: group[group.count / 2], agreeing: group.count)
    }

    /// Whether a value is kept: `signalsNeeded` agreeing, its delay within `range`.
    public static func accepts(_ agreed: Agreement, within range: ClosedRange<Double>) -> Bool {
        agreed.agreeing >= signalsNeeded && range.contains(agreed.delay)
    }
}
