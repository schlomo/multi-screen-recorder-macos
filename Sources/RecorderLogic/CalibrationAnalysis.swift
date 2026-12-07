import Accelerate

/// Finds a calibration run's flashes in a camera file's pictures and its
/// calibration tones in an audio input's sound, and the delay they agree on (D94).
/// Times are seconds on the recording's shared clock.
public enum CalibrationAnalysis {
    /// A delay needs this many signals agreeing: most of the 10 a run shows, so a chance group cannot pass.
    public static let signalsNeeded = 6
    /// Signals agree within one frame of the recording either way of their group's center, in seconds, where one side
    /// is timed by video frames (a camera file's or a screen file's flashes) and the other is not (the aimed times and
    /// the system audio's tones are off the frames), so one delay is found up to a frame early or late: the system
    /// audio's tones against the screen files' flashes, and a camera's flashes against the aimed times (its following
    /// delay).
    public static let agreementOfFrameTimes = frameDuration
    /// A camera's flashes against the screen files' flashes: both on capture times, so two delays differ by the frame
    /// times' jitter and where each flash crossed halfway up between frames. The span of an agreeing group is
    /// `oneFrameAtMost` frames at most, from its lowest delay to its highest: no chain of delays agrees.
    public static let spanOfCameraFrameTimes = oneFrameAtMost * frameDuration
    /// A frame of the recording, in seconds: a camera file and a screen file hold one frame per tick, and a calibration
    /// run keeps each frame's capture time (see `captureTimes`).
    public static let frameDuration = 1.0 / Double(RecorderValues.framesPerSecond)
    /// Two following delays, or a following delay and an agreed delay, at most this many frames apart are a frame apart
    /// at most. Each is a median of flash times less their aimed times, which lie at a different phase of the frames
    /// each flash, so two differ by any amount, not only whole and half frames: a gap near the limit is decided by the
    /// flashes' phases. Measured on ticks, a limit between 1 and 1.5 frames was safe against float rounding of a gap of
    /// a whole frame.
    public static let oneFrameAtMost = 1.25
    /// Calibration tones found in a microphone's sound are timed to the sample: they agree within half a frame of the
    /// recording either way of their group's center, in seconds.
    public static let agreementOfSampleTimes = 0.5 / Double(RecorderValues.framesPerSecond)
    /// How far after its aimed time a signal is looked for: the Osmo's microphone comes about 0.56 s late.
    public static let longestDelay = 0.8
    /// How far before its aimed time a signal is looked for.
    public static let earliest = 0.1
    /// How far before its aimed time a flash is looked for: a camera cannot see a flash before the screens show it,
    /// which they do within one frame of the recording's tick grid of the aimed time.
    public static let flashEarliest = frameDuration
    /// How far after its aimed time a screen file's flash counts, in seconds: the owner's screens showed the flashes 16
    /// to 65 ms after their aimed times (measured on ticks); a screen file showing them later (a starved stream) does not show when the
    /// light came, which a camera's or the system audio's delay is measured against. Known limit: a screen file late by
    /// less than about this less its real lag still counts, and gives a wrong delay (in the review's lab, a window of
    /// 0.15 s let a file 0.1 s late count 8 of 10, and a camera of 350 ms agreed on 267 ms).
    public static let screenFlashLatest = 0.1
    /// How closely a stretch of sound must match the calibration tone's shape, 0 to 1, to be one: a microphone
    /// hearing it matches about 0.5 to 0.7, one hearing none below 0.1.
    public static let toneMatchNeeded: Float = 0.3
    /// A flash makes a brightness (0 to 1) rise at least as far as its rise needed, and its top is at least as far above
    /// the brightness before the search window ... A screen file's rise needed: a screen flashes from black to white.
    public static let screenFlashRiseNeeded = 0.04
    /// The least a camera's rise needed is, however still its picture: about 2.5 brightness levels, twice the largest
    /// rise the owner's still cameras showed between the flashes (0.005).
    public static let flashRiseFloor = 0.01
    /// A camera's rise needed is this many times its quiet rise, so the rises between the flashes are no flash: the
    /// owner's restless BRIO (quiet rise 0.008) then needs 0.033, below its flashes' 0.042.
    public static let flashNoiseFactor = 4.0
    /// The quiet rise is this percentile of the rises between the flashes, about 100 to 140 of them: the level the
    /// brightness keeps, not one moving page (the owner's BRIO: 0.006 at this percentile, 0.15 at the most).
    public static let quietRisePercentile = 0.95
    /// A brightness follows the flashes when at one delay this many of the 10 rise (see `followingDelay`).
    public static let followingFlashesNeeded = 6
    /// A rise only follows a flash when no frame between the search window's start and the rise lies more than this
    /// share of the rise needed below the frame before the window: an auto-exposure's rebound climbs out of a dip.
    public static let noDipShare = 0.25
    /// A fainter follower: a brightness following the flashes when a rise of this share of its rise needed counts.
    public static let fainterFollowerShare = 0.5
    /// The camera is refused when a fainter follower follows the flashes more than this many frames earlier than the
    /// chosen brightness: that may be a faint flash, and the chosen brightness a reaction to it (a blink starts 40 to 50
    /// ms, 1.2 to 1.5 frames, after a flash). It catches a blink starting about a frame after the flash; with the aimed
    /// times off the ticks a small residual passes, a frame late (2 of 60 simulated runs in the review's lab).
    /// The largest lead of a fainter follower in the owner's recordings, measured on ticks, is 7.5 ms; a wrong delay is worse than a refusal.
    public static let fainterFollowerLeadFrames = 0.75
    /// ... within this many frames: a camera's auto-exposure spreads a flash over 2 to 3 frames, a drift is slower.
    public static let flashRiseFrames = 3
    /// A rise following a flash is halfway up within this many frames of its start: a flash's rise is steep.
    public static let flashHalfwayFrames = 2
    /// How long each flash keeps the screens white, in seconds.
    public static let flashLength = 0.1
    /// A rise following a flash falls at least halfway back, after its top, within this many frames of its halfway
    /// frame: the screens are white for `flashLength` (3 frames), and a camera's fall lags them by up to a frame. The
    /// owner's BRIO and Osmo, 70 flashes on 2026-12-03 in the chosen brightness: 69 fell back in 1 to 4 frames (1 in 1,
    /// 19 in 2, 45 in 3, 4 in 4), the Osmo's first at 20:54 not at all while its exposure settled. The Osmo is at the
    /// limit: of its single regions' flashes, 86 of 790 took 4 frames and 23 took 5 to 7 at 20:54, 159 of 561 took 4
    /// and 21 took 5 to 6 at 21:25. A person reacting or moving, or a light switched on, stays up longer; a camera
    /// falling back later sees no flash.
    public static let flashFallFrames = Int((flashLength * Double(RecorderValues.framesPerSecond)).rounded()) + 1
    /// A brightness only follows the flashes at a delay when at the delays more than `flashRiseFrames` frames from it
    /// no rise passing the same rules reaches this share of the flashes' median rise at that delay: movement or flicker rises at many delays,
    /// a single brightening of the picture (a sheet of paper moved) far less than the flashes.
    public static let otherDelayShare = 0.25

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
    /// needed; `found` is the time of the first frame at least halfway up, nil when the rise is no flash;
    /// `crossedHalfway` is when the brightness crossed halfway up (see `halfwayCrossing`), nil with `found` and in a screen file.
    public struct FlashRise: Equatable, Sendable {
        public var baseline: Double
        public var top: Double
        public var frames: Int
        public var before: Double
        public var needed: Double
        public var found: Double?
        public var crossedHalfway: Double?
    }

    /// A camera's own frame interval, as it delivered its frames: the median of the positive gaps between its distinct
    /// capture times (a frame of the recording without gaps to take it from).
    public static func frameInterval(times: [Double]) -> Double {
        let gaps = zip(times, times.dropFirst()).map { $1 - $0 }.filter { $0 > 0 }.sorted()
        return gaps.isEmpty ? frameDuration : gaps[gaps.count / 2]
    }

    /// Frames further apart than this are not interpolated between: a longer gap is frames the camera dropped. It is
    /// 1.5 times the camera's own frame interval (`frameInterval(times:)`), so a slower camera is interpolated as a faster one.
    public static func halfwayGapAtMost(times: [Double]) -> Double {
        1.5 * frameInterval(times: times)
    }

    /// When the brightness crossed `level` going up to frame `at`: between the frame before and it, in proportion to the
    /// brightness, as a camera's frame caught part of the flash in its exposure; frame `at`'s own time without a frame
    /// before it within `gapAtMost` (see `halfwayGapAtMost`). Measured on capture times, this places a flash within a
    /// frame, not only on one.
    static func halfwayCrossing(
        times: [Double], lumas: [Double], at frame: Int, level: Double, gapAtMost: Double? = nil
    ) -> Double {
        guard frame > 0, times[frame] - times[frame - 1] <= gapAtMost ?? halfwayGapAtMost(times: times), lumas[frame] > lumas[frame - 1] else {
            return times[frame]
        }
        let share = min(1, max(0, (level - lumas[frame - 1]) / (lumas[frame] - lumas[frame - 1])))
        return times[frame - 1] + share * (times[frame] - times[frame - 1])
    }

    /// The first rise in `aimed`'s search window that is a flash, else the largest. A flash rises at least
    /// `needed` within `flashRiseFrames` frames, to a top at least `needed` above the brightness just
    /// before the search window (the frame at or before `aimed - flashEarliest`, the first frame when none is): a camera's auto-exposure can dip after
    /// a flash and rebound as far, but only climbs back to where it was. Its time is where the brightness crossed halfway
    /// up (see `halfwayCrossing`; a one-frame jump halfway between the frame before and its own); nil when the window holds no frame. A slow drift (auto-exposure) rises less
    /// in that time; a chance rise (a page moving) is outvoted, as `signalsNeeded` flashes must agree on one delay.
    public static func flashRise(
        times: [Double], lumas: [Double], aimed: Double, needed: Double, gapAtMost: Double? = nil
    ) -> FlashRise? {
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
        guard let candidate = first ?? largest else { return nil }
        // The rise starts at the frame in it that climbs the furthest within `flashRiseFrames` frames: a frame ahead of
        // a climb over several frames (a camera's auto-exposure) would cut off its top. Flat frames ahead of it are no
        // part of it, and it goes on as far as it climbs within `flashRiseFrames` frames from there.
        var best = candidate
        for baseline in candidate.baseline..<(candidate.baseline + candidate.frames) {
            for frames in 1...flashRiseFrames where baseline + frames < lumas.count {
                let rise = lumas[baseline + frames] - lumas[baseline]
                if rise > best.rise { best = (baseline, frames, rise) }
            }
        }
        while best.frames > 1, lumas[best.baseline + 1] <= lumas[best.baseline] {
            best = (best.baseline + 1, best.frames - 1, lumas[best.baseline + best.frames] - lumas[best.baseline + 1])
        }
        for frames in best.frames...flashRiseFrames where best.baseline + frames < lumas.count {
            let rise = lumas[best.baseline + frames] - lumas[best.baseline]
            if rise > best.rise { best = (best.baseline, frames, rise) }
        }
        let baseline = lumas[best.baseline]
        let halfwayLevel = baseline + best.rise / 2
        let found = isFlash(best) ? (best.baseline + 1...best.baseline + best.frames).first { lumas[$0] >= halfwayLevel } : nil
        return FlashRise(
            baseline: baseline, top: baseline + best.rise, frames: best.frames, before: before, needed: needed, found: found.map { times[$0] },
            crossedHalfway: found.map { halfwayCrossing(times: times, lumas: lumas, at: $0, level: halfwayLevel, gapAtMost: gapAtMost) })
    }

    /// When each aimed flash crossed halfway up in a camera's frames (see `flashRise`); a camera that does not see a
    /// screen has none.
    public static func flashes(times: [Double], lumas: [Double], aimed: [Double], needed: Double) -> [Double] {
        let gapAtMost = halfwayGapAtMost(times: times)
        return aimed.compactMap { flashRise(times: times, lumas: lumas, aimed: $0, needed: needed, gapAtMost: gapAtMost)?.crossedHalfway }
    }

    /// The `quietRisePercentile` of the rises within `flashRiseFrames` frames (as `flashRise` measures them) between
    /// the flashes: each after one flash's search window and before the next one's, never before the first flash or
    /// after the last, where the screens go black and come back. 0 without any.
    public static func quietRise(times: [Double], lumas: [Double], aimed: [Double]) -> Double {
        let isQuiet = times.map { time in zip(aimed, aimed.dropFirst()).contains { time > $0 + longestDelay && time < $1 - flashEarliest } }
        let rises = lumas.indices.dropLast(flashRiseFrames).filter { isQuiet[$0...$0 + flashRiseFrames].allSatisfy(\.self) }
            .map { frame in (1...flashRiseFrames).map { lumas[frame + $0] - lumas[frame] }.max()! }.sorted()
        guard !rises.isEmpty else { return 0 }
        return max(0, rises[Int(quietRisePercentile * Double(rises.count - 1))])
    }

    /// The rise a flash needs in a camera's brightness: `flashNoiseFactor` times its quiet rise, at least
    /// `flashRiseFloor`.
    public static func riseNeeded(times: [Double], lumas: [Double], aimed: [Double]) -> Double {
        riseNeeded(quiet: quietRise(times: times, lumas: lumas, aimed: aimed))
    }

    static func riseNeeded(quiet: Double) -> Double { max(flashRiseFloor, flashNoiseFactor * quiet) }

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

        /// One line: `flash at 2.000 s: found at 2.200 s (+0.200 s), halfway up at 2.183 s (+0.183 s), brightness rise 0.60
    /// from 0.20 to 0.80 in 1 frame` (the first frame at least halfway up, then where the brightness crossed halfway up,
    /// `FlashRise.crossedHalfway`, which a camera's delay is timed at);
        /// a flash not found says why: `not found, brightness rise 0.01 from 0.20 to 0.21 in 1 frame, 0.040 needed`,
        /// `not found, brightness rise 0.05 from 0.15 to 0.20 in 2 frames, a top 0.040 above 0.20 needed` (a rebound),
        /// or `not found, no frame in the search window`.
        public var text: String {
            let crossed = rise?.crossedHalfway.map { String(format: ", halfway up at %.3f s (%+.3f s)", $0, $0 - aimed) } ?? ""
            let seen = (found.map { String(format: "found at %.3f s (%+.3f s)", $0, $0 - aimed) } ?? "not found") + crossed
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

    /// For each aimed flash, where the frames show it and the brightness rise taken for it (see `flashRise`). A screen
    /// file's (`betweenFrames` false) has no halfway crossing: its frames jump at the moment the screen shows the change.
    public static func flashDetails(
        times: [Double], lumas: [Double], aimed: [Double], needed: Double, betweenFrames: Bool = true
    ) -> [SignalDetail] {
        let gapAtMost = halfwayGapAtMost(times: times)
        return aimed.map { time in
            var rise = flashRise(times: times, lumas: lumas, aimed: time, needed: needed, gapAtMost: gapAtMost)
            if !betweenFrames { rise?.crossedHalfway = nil }
            return SignalDetail(
                kind: .flash, aimed: time, found: rise?.found, measure: rise.map { $0.top - $0.baseline } ?? 0, rise: rise)
        }
    }

    /// A camera file's picture is read as a grid of this many regions across and down, numbered row by row from the
    /// top left: a screen seen in a corner rises far within its regions, though little in the whole picture.
    public static let regionColumns = 16
    public static let regionRows = 9
    /// Of the regions following the flashes first, those kept show them at least this share as strongly as the
    /// strongest (see `FlashSignal.strength`): the regions facing a screen rise alike, one seeing a reflection far less.
    public static let regionStrengthShare = 0.5

    /// The brightness per frame (0 to 1) a camera's flashes are found in: the mean of `regionsUsed` of the picture's
    /// `regionsInPicture` regions, with its quiet rise, the rise a flash needs in it (see `riseNeeded`) and its
    /// following delay, the delay it follows the flashes at (see `followingDelay`): not the delay its flashes agree on,
    /// which is the one kept (see `agreement`).
    public struct FlashSignal: Equatable, Sendable {
        public var lumas: [Double]
        public var regionsUsed: Int
        public var regionsInPicture: Int
        public var quiet: Double
        public var needed: Double
        public var followingDelay: Double

        /// How strongly it shows the flashes: its median rise at them (see `flashRise`) over its rise needed.
        func strength(times: [Double], aimed: [Double]) -> Double {
            let gapAtMost = halfwayGapAtMost(times: times)
            let rises = aimed.compactMap { flashRise(times: times, lumas: lumas, aimed: $0, needed: needed, gapAtMost: gapAtMost).map { $0.top - $0.baseline } }.sorted()
            guard !rises.isEmpty else { return 0 }
            return (rises[(rises.count - 1) / 2] + rises[rises.count / 2]) / 2 / needed
        }

        /// The delay its flashes, looked for after the aimed times (see `flashes`), agree on (see `delay`) against each
        /// flash's time in the screen files (see `screenFlashes`): the screens show a flash a frame or two after its
        /// aimed time, unevenly, and a camera sees what they show. A flash no screen file shows is not counted.
        public func agreement(times: [Double], aimed: [Double], screenFlashes: [Double]) -> Agreement? {
            CalibrationAnalysis.delay(
                of: CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: aimed, needed: needed), aimed: screenFlashes,
                spanningAtMost: spanOfCameraFrameTimes)
        }

        /// The delay its flashes (see `flashes`) agree on (see `delay`) against the aimed times, as its following delay
        /// is measured.
        public func agreement(times: [Double], aimed: [Double]) -> Agreement? {
            CalibrationAnalysis.delay(
                of: CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: aimed, needed: needed), aimed: aimed,
                within: agreementOfFrameTimes)
        }

        /// `6 of 144 regions`, or `the whole picture` when it is the mean of all.
        public var text: String { regionsUsed == regionsInPicture ? "the whole picture" : "\(regionsUsed) of \(regionsInPicture) regions" }

        /// `6 of 144 regions, following the flashes at +0.188 s`.
        public var followingText: String { String(format: "%@, following the flashes at %+.3f s", text, followingDelay) }
    }

    /// Why a camera's flashes are not timed (see `flashSignal`): its kind, named as the result its row shows, and the
    /// chosen brightness, when a brightness followed the flashes, whose agreement the row shows, never kept.
    public struct Refusal: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// No part of the picture follows the flashes.
            case noSignal
            /// The picture follows them at two delays, or its flashes agree on a delay other than the one it follows them at.
            case flashesAtTwoDelays
            /// The regions following them first do not follow them together.
            case flashesUneven
        }
        public var kind: Kind
        public var chosen: FlashSignal?
    }

    /// Each frame's mean brightness over all its regions.
    public static func wholePicture(_ frames: [[Double]]) -> [Double] {
        frames.map { $0.reduce(0, +) / Double(max($0.count, 1)) }
    }

    /// For each delay `followingDelay` tries, one frame of the recording apart from `-flashEarliest` to `longestDelay`:
    /// for each aimed flash, the frame just before its search window and the frame at or before the aimed time plus
    /// that delay, while that is before the next flash's search window: a rise after it may be the next flash.
    static func flashFrames(times: [Double], aimed: [Double]) -> [[(aimed: Double, before: Int, at: Int)]] {
        stride(from: -flashEarliest, through: longestDelay, by: frameDuration).map { delay in
            aimed.compactMap { time in
                guard aimed.allSatisfy({ $0 <= time || time + delay < $0 - flashEarliest }),
                      let at = times.lastIndex(where: { $0 <= time + delay }), at + flashRiseFrames < times.count else { return nil }
                return (time, times.lastIndex { $0 <= time - flashEarliest } ?? 0, at)
            }
        }
    }

    /// The delay a brightness follows the flashes at, nil when it follows none. It follows them at the earliest delay
    /// (see `flashFrames`) at which at least `followingFlashesNeeded` of them rise at least `needed` within
    /// `flashRiseFrames` frames from the frame at that delay, halfway up within `flashHalfwayFrames` frames, to a top as
    /// far above the frame before the search window, with no frame between more than `noDipShare` of it below that
    /// frame, and fall at least halfway back after their top within `flashFallFrames` frames of the halfway frame, while
    /// at the delays more than `flashRiseFrames` frames away no rise passing these same rules reaches `otherDelayShare` of
    /// their median rise: movement or flicker rises at
    /// many delays, an auto-exposure's rebound climbs out of a dip, a reaction stays up. The delay is the median of
    /// when those flashes crossed halfway up (see `halfwayCrossing`) less their aimed times, as the flashes found are timed.
    static func followingDelay(times: [Double], lumas: [Double], needed: Double, frames: [[(aimed: Double, before: Int, at: Int)]]) -> Double? {
        let gapAtMost = halfwayGapAtMost(times: times)
        let delays = frames.map { flashes in
            flashes.compactMap { flash -> (delay: Double, rise: Double)? in
                let before = lumas[flash.before]
                let start = lumas[flash.at]
                let rising = (flash.at + 1)...(flash.at + flashRiseFrames)
                let topFrame = rising.max { lumas[$0] < lumas[$1] }!
                let top = lumas[topFrame]
                let lowest = flash.before <= flash.at ? lumas[flash.before...flash.at].min()! : start
                let halfwayLevel = start + (top - start) / 2
                guard top - start >= needed, top - before >= needed, before - lowest <= noDipShare * needed,
                      let halfwayFrame = (flash.at + 1...flash.at + flashHalfwayFrames).first(where: { lumas[$0] >= halfwayLevel }),
                      halfwayFrame + flashFallFrames < lumas.count,
                      lumas[(topFrame + 1)...(halfwayFrame + flashFallFrames)].contains(where: { $0 <= halfwayLevel })
                else { return nil }
                return (halfwayCrossing(times: times, lumas: lumas, at: halfwayFrame, level: halfwayLevel, gapAtMost: gapAtMost) - flash.aimed, top - start)
            }
        }
        guard let first = delays.firstIndex(where: { $0.count >= followingFlashesNeeded }) else { return nil }
        let found = delays[first].map(\.delay).sorted()
        let rises = delays[first].map(\.rise).sorted()
        let rise = (rises[(rises.count - 1) / 2] + rises[rises.count / 2]) / 2
        let others = delays.indices.filter { abs($0 - first) > flashRiseFrames }
        guard others.allSatisfy({ delays[$0].allSatisfy { $0.rise < otherDelayShare * rise } }) else { return nil }
        return (found[(found.count - 1) / 2] + found[found.count / 2]) / 2
    }

    /// The signal a camera's flashes are found in, from each frame's regions (each frame the same regions), or why
    /// they are not timed, and either way a text for `--debug`: of the regions that follow the flashes (see
    /// `followingDelay`), those following first, within a frame of the earliest (`oneFrameAtMost`), are a screen's
    /// light; reactions, rebounds and lagging screens come later. The signal is the mean of those at least
    /// `regionStrengthShare` as strong as their strongest, or the whole picture when it follows the flashes as early and
    /// shows them at least as strongly. Refused when nothing follows the flashes (`noSignal`), when the mean of those
    /// regions does not follow them (`flashesUneven`; the chosen brightness is then the strongest of them), or
    /// (`flashesAtTwoDelays`) when a fainter follower (`fainterFollowerShare`) follows them more than
    /// `fainterFollowerLeadFrames` frames earlier (a faint flash before a reaction to it), when regions following later
    /// show them more strongly, or when the delay the chosen brightness's flashes agree on is more than a frame from
    /// the one it follows them at (`oneFrameAtMost`: a rise of the rise needed before the brightening that follows).
    public static func flashSignal(
        times: [Double], regions frames: [[Double]], aimed: [Double]
    ) -> (signal: FlashSignal?, refusal: Refusal?, why: String) {
        let regionCount = frames.first?.count ?? 0
        let flashFrames = flashFrames(times: times, aimed: aimed)
        func following(_ lumas: [Double], regionsUsed: Int) -> FlashSignal? {
            let quiet = quietRise(times: times, lumas: lumas, aimed: aimed)
            let needed = riseNeeded(quiet: quiet)
            guard let delay = followingDelay(times: times, lumas: lumas, needed: needed, frames: flashFrames) else { return nil }
            return FlashSignal(
                lumas: lumas, regionsUsed: regionsUsed, regionsInPicture: regionCount, quiet: quiet, needed: needed, followingDelay: delay)
        }
        func refused(_ kind: Refusal.Kind, _ chosen: FlashSignal?, _ why: String) -> (FlashSignal?, Refusal?, String) {
            (nil, Refusal(kind: kind, chosen: chosen), why)
        }
        let whole = following(wholePicture(frames), regionsUsed: regionCount)
        let regions = (0..<regionCount).compactMap { region in
            following(frames.map { $0[region] }, regionsUsed: 1).map { (region: region, signal: $0, strength: $0.strength(times: times, aimed: aimed)) }
        }
        guard let earliest = (regions.map(\.signal.followingDelay) + [whole?.followingDelay].compactMap(\.self)).min() else {
            return refused(.noSignal, nil, "no part of its picture follows the flashes")
        }
        let isFirst = { (signal: FlashSignal) in signal.followingDelay < earliest + oneFrameAtMost * frameDuration }
        let first = regions.filter { isFirst($0.signal) }
        let wholeFirst = whole.flatMap { isFirst($0) ? $0 : nil }
        var chosen: FlashSignal?
        if let strongest = first.map(\.strength).max() {
            let kept = first.filter { $0.strength >= regionStrengthShare * strongest }.map(\.region)
            chosen = kept.count == regionCount ? whole : following(
                frames.map { frame in kept.reduce(0) { $0 + frame[$1] } / Double(kept.count) }, regionsUsed: kept.count)
        }
        if let wholeFirst, chosen.map({ wholeFirst.strength(times: times, aimed: aimed) >= $0.strength(times: times, aimed: aimed) }) ?? true {
            chosen = wholeFirst
        }
        guard let chosen else {
            return refused(.flashesUneven, first.max { $0.strength < $1.strength }?.signal,
                           "the regions following the flashes first do not follow them together")
        }
        let fainterFollowerDelay = ([wholePicture(frames)] + (0..<regionCount).map { region in frames.map { $0[region] } }).compactMap { lumas in
            followingDelay(times: times, lumas: lumas, needed: fainterFollowerShare * riseNeeded(quiet: quietRise(times: times, lumas: lumas, aimed: aimed)), frames: flashFrames)
        }.min()
        if let fainterFollowerDelay, fainterFollowerDelay < chosen.followingDelay - fainterFollowerLeadFrames * frameDuration {
            return refused(.flashesAtTwoDelays, chosen, String(
                format: "a fainter part of its picture follows the flashes earlier, at %+.3f s, than %@", fainterFollowerDelay, chosen.followingText))
        }
        let strength = chosen.strength(times: times, aimed: aimed)
        if let later = regions.filter({ !isFirst($0.signal) && $0.strength > strength }).max(by: { $0.strength < $1.strength }) {
            return refused(.flashesAtTwoDelays, chosen, String(
                format: "regions following the flashes at %+.3f s show them more strongly than %@", later.signal.followingDelay, chosen.followingText))
        }
        if let agreed = chosen.agreement(times: times, aimed: aimed), !agreesNear(agreed, followingDelay: chosen.followingDelay) {
            return refused(.flashesAtTwoDelays, chosen, String(
                format: "its flashes agree on %+.3f s, more than a frame from %@", agreed.delay, chosen.followingText))
        }
        return (chosen, nil, chosen.followingText)
    }

    /// Whether the delay a brightness's flashes agree on is a frame at most (`oneFrameAtMost`) from the delay it follows
    /// them at; with fewer than `signalsNeeded` agreeing no delay is kept, so any is.
    static func agreesNear(_ agreed: Agreement, followingDelay: Double) -> Bool {
        agreed.agreeing < signalsNeeded || abs(agreed.delay - followingDelay) <= oneFrameAtMost * frameDuration
    }

    /// For each aimed flash, the earliest frame any screen file shows it in (see `screenFlash`): the screens flash at
    /// once. `screens` are each screen file's flashes; a flash no screen shows has none.
    public static func screenFlashes(_ screens: [[Double]], aimed: [Double]) -> [Double] {
        aimed.compactMap { time in screens.compactMap { screenFlash($0, aimed: time) }.min() }
    }

    /// How far apart the screen files show the flashes, in seconds: the median over the flashes of the latest less the
    /// earliest screen file's frame showing each; 0 with one screen or none.
    public static func screensApart(_ screens: [[Double]], aimed: [Double]) -> Double {
        let apart = aimed.compactMap { time -> Double? in
            let shown = screens.compactMap { screenFlash($0, aimed: time) }
            return shown.max().map { $0 - shown.min()! }
        }.sorted()
        guard !apart.isEmpty else { return 0 }
        return (apart[(apart.count - 1) / 2] + apart[apart.count / 2]) / 2
    }

    /// The frame of a screen file's `flashes` showing the flash aimed at `time`: the first from `flashEarliest` before
    /// it to `screenFlashLatest` after it.
    static func screenFlash(_ flashes: [Double], aimed time: Double) -> Double? {
        flashes.filter { $0 >= time - flashEarliest && $0 <= time + screenFlashLatest }.min()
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
    /// (`agreementOfFrameTimes`, `agreementOfSampleTimes`) either way of one of them, or a group spanning at most
    /// `spanOfCameraFrameTimes`, with how many are in it.
    public struct Agreement: Equatable, Sendable {
        public var delay: Double
        public var agreeing: Int
        /// Another group as large agrees on a delay more than half a frame away: no delay is one the signals agree on (`accepts` says no).
        public var ambiguous: Bool

        public init(delay: Double, agreeing: Int, ambiguous: Bool = false) {
            self.delay = delay
            self.agreeing = agreeing
            self.ambiguous = ambiguous
        }
    }

    /// Each signal paired with the aimed time it comes after within the search window; the largest group within
    /// `agreement` either way of one of them, nil without signals. The caller picks `agreement` by what times its
    /// signals: `agreementOfFrameTimes` or `agreementOfSampleTimes`; a camera's against the screen files', both on
    /// capture times, is `delay(of:aimed:spanningAtMost:)`.
    public static func delay(of signals: [Double], aimed: [Double], within agreement: Double) -> Agreement? {
        let delays = aimed.compactMap { delay(of: signals, after: $0) }.sorted()
        return largest(of: delays.map { center in delays.filter { abs($0 - center) <= agreement } })
    }

    /// As `delay(of:aimed:within:)`, but a group's members all lie within `span` of each other, from its lowest to its
    /// highest: a chain of delays each within the window of the next is no agreement, and two largest groups whose
    /// medians lie more than half a frame apart are `ambiguous`.
    public static func delay(of signals: [Double], aimed: [Double], spanningAtMost span: Double) -> Agreement? {
        let delays = aimed.compactMap { delay(of: signals, after: $0) }.sorted()
        let groups = delays.map { lowest in delays.filter { $0 >= lowest && $0 - lowest <= span } }
        guard var agreement = largest(of: groups) else { return nil }
        let largestGroups = groups.filter { $0.count == agreement.agreeing }
        agreement.ambiguous = largestGroups.contains { abs($0[$0.count / 2] - agreement.delay) > frameDuration / 2 }
        return agreement
    }

    private static func largest(of groups: [[Double]]) -> Agreement? {
        guard let group = groups.max(by: { $0.count < $1.count }) else { return nil }
        return Agreement(delay: group[group.count / 2], agreeing: group.count)
    }

    /// The delay of the first of `signals` within the search window of `time` (from `earliest` before it to
    /// `longestDelay` after it), nil when none is.
    public static func delay(of signals: [Double], after time: Double) -> Double? {
        signals.map { $0 - time }.filter { $0 >= -earliest && $0 <= longestDelay }.min()
    }

    /// Each frame time read from a file (seconds from its first frame) as that frame's capture time: a file holds a
    /// frame per tick, so a time's frame is its count of ticks from the first. nil when one lies beyond them.
    public static func captureTimes(of times: [Double], frameCaptureTimes: [Double]) -> [Double]? {
        var mapped: [Double] = []
        for time in times {
            let index = Int((time / frameDuration).rounded())
            guard frameCaptureTimes.indices.contains(index) else { return nil }
            mapped.append(frameCaptureTimes[index])
        }
        return mapped
    }

    /// A camera's frame interval for its saved picture delay: as it delivered its frames when slower than the ticks (a
    /// recording then keeps every one of them, so its distinct capture times show it on average, a camera slowed in dim light or set below
    /// 30 fps by a format whose ranges leave out 30 included), else the rate the recorder sets (`CameraFormat.frameInterval`),
    /// as a recording keeps only the frames its ticks show.
    public static func cameraFrameInterval(times: [Double], format: CameraFormat) -> Double {
        let distinct = Set(times)
        guard distinct.count > 1, let first = distinct.min(), let last = distinct.max() else { return format.frameInterval }
        let delivered = (last - first) / Double(distinct.count - 1)
        return delivered > 1.1 * frameDuration ? delivered : format.frameInterval
    }

    /// A camera's saved picture delay: its flashes' halfway delay (see `halfwayCrossing`), measured to halfway between
    /// a frame and the one before, plus half its frame interval (`cameraFrameInterval(times:format:)`), as a recording shows a flash from the frame after.
    public static func pictureDelay(halfwayDelay: Double, frameInterval: Double) -> Double {
        halfwayDelay + frameInterval / 2
    }

    /// Whether a value is kept: `signalsNeeded` agreeing, not `ambiguous`, its delay within `range`.
    public static func accepts(_ agreed: Agreement, within range: ClosedRange<Double>) -> Bool {
        agreed.agreeing >= signalsNeeded && !agreed.ambiguous && range.contains(agreed.delay)
    }
}
