import Foundation

/// Which captured screen frame a feed frame shows: the newest captured at or before `time` (the feed frame's time
/// less the feed delay); nil before the first.
public enum FeedFrameSchedule {
    public static func shown(at time: Double, captured times: [Double]) -> Int? {
        times.lastIndex { $0 <= time }
    }
}

/// What a scene does to the test camera's picture during a calibration run, so a calibration rule that latches on
/// to a clean picture is caught (`calibration-fuzz`): each a kind a real room shows, its strength drawn from the
/// run's seed within ranges that are data (`EndToEndValues`).
public struct SceneEffect: Sendable, Equatable, CustomStringConvertible {
    public enum Kind: String, Sendable, CaseIterable {
        /// A bright block moving across the picture, unrelated to the flashes.
        case motion
        /// The whole picture's brightness jumping from frame to frame, as under a flickering lamp.
        case flicker
        /// Part of the picture brightening about 150 ms after each flash, as a person reacting.
        case reaction
        /// A second, fainter copy of the picture lagging behind it, as a reflection or a slow screen.
        case laggingPicture = "lagging-picture"
        /// The picture dipping after each flash and overshooting back, as an auto-exposure.
        case exposureDip = "exposure-dip"
        /// A dark room: the picture dimmed, so the flash is faint.
        case dark
        /// A lit room: the picture bright, so the flash has little room to rise.
        case lit
    }

    public var kind: Kind
    /// The effect's strength, a fraction of the full brightness range (0 to 1).
    public var strength: Double
    /// Its time: the motion's period, the flicker's frame-to-frame seed, the reaction's delay, the lag, the dip's
    /// length; seconds.
    public var seconds: Double

    public init(kind: Kind, strength: Double, seconds: Double) {
        self.kind = kind
        self.strength = strength
        self.seconds = seconds
    }

    public var description: String { String(format: "%@ (strength %.2f, %.3f s)", kind.rawValue, strength, seconds) }

    /// One effect of the kind, drawn.
    public static func draw(_ kind: Kind, using draws: inout SeededDraws) -> SceneEffect {
        let ranges = EndToEndValues.sceneEffects[kind]!
        return SceneEffect(kind: kind, strength: draws.rounded(in: ranges.strength), seconds: draws.rounded(in: ranges.seconds))
    }

    /// How the whole picture's brightness is changed at camera time `t`, `sinceFlash` after the latest flash the
    /// camera shows: luma' = black + (luma − black) × gain + offset, in luma levels.
    public func tone(at t: Double, sinceFlash: Double?) -> (gain: Double, offset: Double) {
        let range = Double(CameraPicture.white - CameraPicture.black)
        switch kind {
        case .flicker:
            // A different level each frame, the same for the same frame: noise from the frame's number.
            var draws = SeededDraws(seed: UInt64(bitPattern: Int64((t * 30).rounded())) ^ UInt64(seconds * 1000))
            return (1, (Double.random(in: -1...1, using: &draws)) * strength * range)
        case .exposureDip:
            guard let since = sinceFlash, since >= 0, since < 2 * seconds else { return (1, 0) }
            // Down by `strength` over the first half, back up past 1 by half of it over the second, then settled.
            let phase = since / seconds
            return phase < 1 ? (1 - strength * sin(phase * .pi), 0) : (1 + strength / 2 * sin((phase - 1) * .pi), 0)
        case .dark: return (1 - strength, 0)
        case .lit: return (1 - strength / 2, strength * range)
        case .motion, .reaction, .laggingPicture: return (1, 0)
        }
    }

    /// The bright block the effect paints, in the picture's place, at camera time `t`; nil when none.
    public func block(in place: PixelRect, at t: Double, sinceFlash: Double?) -> (rect: PixelRect, luma: UInt8)? {
        let side = max(2, place.height / 3)
        let level = UInt8(Double(CameraPicture.black) + strength * Double(CameraPicture.white - CameraPicture.black))
        switch kind {
        case .motion:
            let travel = Double(max(place.width - side, 1))
            let phase = (t / seconds).truncatingRemainder(dividingBy: 2)
            let x = Int(travel * (phase < 1 ? phase : 2 - phase))
            return (PixelRect(x: place.x + x, y: place.y + place.height / 3, width: side, height: side), level)
        case .reaction:
            guard let since = sinceFlash, since >= seconds, since < seconds + 0.4 else { return nil }
            return (PixelRect(x: place.x + place.width - side, y: place.y + place.height - side, width: side, height: side), level)
        default: return nil
        }
    }

    /// The lag and weight of the second picture, for the lagging picture.
    public var secondPicture: (lag: Double, weight: Double)? { kind == .laggingPicture ? (seconds, strength) : nil }

    /// Applies the tone to a luma sample.
    public static func apply(_ tone: (gain: Double, offset: Double), to luma: UInt8) -> UInt8 {
        let black = Double(CameraPicture.black)
        let value = black + (Double(luma) - black) * tone.gain + tone.offset
        return UInt8(min(Double(CameraPicture.white), max(black, value.rounded())))
    }
}

/// The flashes the feed sees in its own screen capture: a frame whose mean brightness rose by at least
/// `EndToEndValues.flashSeenRise` (0 to 1) over the frame before starts one.
public struct FlashTrail: Sendable {
    private var previous: Double?
    public private(set) var onsets: [Double] = []

    public init() {}

    public mutating func add(time: Double, meanBrightness: Double) {
        if let previous, meanBrightness - previous >= EndToEndValues.flashSeenRise { onsets.append(time) }
        previous = meanBrightness
        if onsets.count > 32 { onsets.removeFirst(onsets.count - 32) }
    }

    /// How long before `time` the latest flash at or before it started; nil before the first.
    public func sinceFlash(at time: Double) -> Double? {
        onsets.last { $0 <= time }.map { time - $0 }
    }
}
