import Foundation

/// What the audio relay does to the system audio before it plays it into the loopback device the recorder records
/// as a microphone (docs/design/end-to-end-tests.md, "The audio relay"): the sound the tap heard at host time T is
/// played at host time T + delay, by the two devices' own time stamps, so the delay holds whatever the devices'
/// latencies; scaled, with noise. Real-time safe: the buffer is made once, nothing allocates while it runs.
public struct AudioRelayLine: Sendable {
    public let delay: Double
    public let sampleRate: Double
    public var gain: Float
    /// The noise's amplitude, added evenly distributed between minus and plus it.
    public var noise: Float
    private var buffer: [Float]
    /// How many samples were written, and the host time of the latest block's first.
    private var written = 0
    private var latest: (index: Int, time: Double)?
    private var noiseState: UInt64
    /// Where the next block on each side should start, by the one before.
    private var nextWrite: Double?
    private var nextRead: Double?
    /// How many blocks started more than `slipTolerance` from where the one before ended, and the largest such step:
    /// the relay's delay may have moved then.
    public private(set) var slips = 0
    public private(set) var largestSlip = 0.0
    static let slipTolerance = 0.001

    public init(delay: Double, sampleRate: Double, gain: Float, noise: Float, seed: UInt64, longestBlock: Int = 8192) {
        precondition(delay >= 0, "a delay is never negative")
        self.delay = delay
        self.sampleRate = sampleRate
        self.gain = gain
        self.noise = noise
        // The delay, a second for the devices' latencies and the longest block.
        buffer = [Float](repeating: 0, count: Int((delay + 1) * sampleRate) + longestBlock)
        noiseState = seed | 1
    }

    /// Keeps `frames` mono samples the tap heard, the first at host time `time` (seconds).
    public mutating func write(_ input: UnsafePointer<Float>, frames: Int, at time: Double) {
        nextWrite = check(time, against: nextWrite, frames: frames)
        let count = buffer.count, written = self.written
        buffer.withUnsafeMutableBufferPointer { ring in
            for frame in 0..<frames { ring[(written + frame) % count] = input[frame] }
        }
        latest = (written, time)
        self.written += frames
    }

    /// Writes `frames` samples to be played from host time `time` on: each the sample heard `delay` before, scaled,
    /// with noise; silence where nothing was heard then or it is no longer kept.
    public mutating func read(_ output: UnsafeMutablePointer<Float>, frames: Int, at time: Double) {
        nextRead = check(time, against: nextRead, frames: frames)
        let count = buffer.count, written = self.written, gain = self.gain, noise = self.noise
        var state = noiseState
        let first = latest.map { $0.index + Int(((time - delay - $0.time) * sampleRate).rounded()) }
        buffer.withUnsafeBufferPointer { ring in
            for frame in 0..<frames {
                var heard: Float = 0
                if let first {
                    let index = first + frame
                    if index >= 0, index < written, index >= written - count { heard = ring[index % count] }
                }
                output[frame] = heard * gain + (noise > 0 ? Self.nextNoise(&state) * noise : 0)
            }
        }
        noiseState = state
    }

    /// Counts a slip when the block does not start at `next`; where the following block should start.
    private mutating func check(_ time: Double, against next: Double?, frames: Int) -> Double {
        if let next, abs(time - next) > Self.slipTolerance {
            slips += 1
            largestSlip = max(largestSlip, abs(time - next))
        }
        return time + Double(frames) / sampleRate
    }

    /// Evenly between -1 and 1, from a xorshift generator: no lock, no allocation.
    private static func nextNoise(_ state: inout UInt64) -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state >> 40) / Float(1 << 23) - 1
    }
}

/// What a calibration run's microphone hears, beside the scene's picture (`calibration-fuzz`).
public struct MicrophoneEffect: Sendable, Equatable, CustomStringConvertible {
    public enum Kind: String, Sendable, CaseIterable {
        /// A clean signal: the relay's delay only.
        case clean
        /// Noise added at a level drawn against the calibration tones.
        case noise
        /// The signal at a low level.
        case low
        /// Nothing at all: the microphone hears no tone.
        case silence
    }

    public var kind: Kind
    public var gain: Float
    public var noise: Float

    public static let clean = MicrophoneEffect(kind: .clean, gain: 1, noise: 0)

    public var description: String { String(format: "%@ (gain %.3f, noise %.3f)", kind.rawValue, gain, noise) }

    /// One effect of the kind, its level drawn within `EndToEndValues.microphoneEffects`.
    public static func draw(_ kind: Kind, using draws: inout SeededDraws) -> MicrophoneEffect {
        let range = EndToEndValues.microphoneEffects[kind]!
        let level = Float(draws.rounded(in: range))
        return switch kind {
        case .clean: clean
        case .noise: MicrophoneEffect(kind: kind, gain: 1, noise: level)
        case .low: MicrophoneEffect(kind: kind, gain: level, noise: 0)
        case .silence: MicrophoneEffect(kind: kind, gain: 0, noise: 0)
        }
    }
}
