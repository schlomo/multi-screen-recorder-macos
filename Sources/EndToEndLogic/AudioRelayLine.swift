import Foundation

/// What the audio relay does to the system audio before it plays it into the loopback device the recorder records
/// as a microphone (docs/design/vm-test-devices.md): the sound the tap heard at host time T is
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
    /// When each loud sound the tap heard started, by its time stamps: one at `loud` or more after `quiet` seconds
    /// below it, half a calibration tone's peak of 0.3; at most `onsetCapacity`, so keeping one never allocates.
    public private(set) var onsets: [Double] = []
    /// When each onset's sample was written into the loopback device, by its time stamps: the relay's delay of that
    /// sound is it less the onset, whatever slipped between.
    public private(set) var copies: [Double] = []
    private var onsetIndexes: [Int] = []
    private var quietSamples = Int.max
    static let loud: Float = 0.15
    static let quiet = 0.1
    static let onsetCapacity = 64

    public init(delay: Double, sampleRate: Double, gain: Float, noise: Float, seed: UInt64, longestBlock: Int = 8192) {
        precondition(delay >= 0, "a delay is never negative")
        self.delay = delay
        self.sampleRate = sampleRate
        self.gain = gain
        self.noise = noise
        // The delay, a second for the devices' latencies and the longest block.
        buffer = [Float](repeating: 0, count: Int((delay + 1) * sampleRate) + longestBlock)
        noiseState = seed | 1
        onsets.reserveCapacity(Self.onsetCapacity)
        copies.reserveCapacity(Self.onsetCapacity)
        onsetIndexes.reserveCapacity(Self.onsetCapacity)
    }

    /// Keeps `frames` mono samples the tap heard, the first at host time `time` (seconds).
    public mutating func write(_ input: UnsafePointer<Float>, frames: Int, at time: Double) {
        nextWrite = check(time, against: nextWrite, frames: frames)
        let count = buffer.count, written = self.written
        buffer.withUnsafeMutableBufferPointer { ring in
            for frame in 0..<frames { ring[(written + frame) % count] = input[frame] }
        }
        let quietLeast = Int((Self.quiet * sampleRate).rounded())
        for frame in 0..<frames {
            if abs(input[frame]) < Self.loud {
                quietSamples = quietSamples == .max ? .max : quietSamples + 1
                continue
            }
            if quietSamples >= quietLeast, onsets.count < Self.onsetCapacity {
                onsets.append(time + Double(frame) / sampleRate)
                onsetIndexes.append(written + frame)
            }
            quietSamples = 0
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
        if let first {
            for frame in 0..<frames where copies.count < onsetIndexes.count {
                let index = first + frame
                if index < written, index >= written - count, index >= onsetIndexes[copies.count] {
                    copies.append(time + Double(frame) / sampleRate)
                }
            }
        }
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

    /// Starts the count of slips and the largest step again.
    public mutating func resetSlips() {
        slips = 0
        largestSlip = 0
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

/// How much later the relay's tap stamps a sound than the default output plays it, from marks another process
/// played at known output time stamps (`AudioRelayLine.onsets` the heard ones): about 21 ms, once 11 ms earlier,
/// changing with the devices' start (measured 2026-12-04), so the audio input delay's truth adds it per run.
public enum TapOffset {
    /// The farthest a mark is heard from where it was played, and the most the marks may disagree.
    static let reach = 0.1
    public static let agreement = 0.0005

    /// The marks' median offset; nil unless every mark was heard once within `reach` and all agree within `agreement`.
    public static func measure(played: [Double], heard: [Double]) -> Double? {
        var offsets: [Double] = []
        for mark in played {
            let near = heard.filter { abs($0 - mark) <= reach }
            guard near.count == 1 else { return nil }
            offsets.append(near[0] - mark)
        }
        guard let low = offsets.min(), let high = offsets.max(), high - low <= agreement else { return nil }
        return offsets.sorted()[offsets.count / 2]
    }
}

/// The relay's delay over a run's sounds, each its copy less its onset (`AudioRelayLine.copies`): the microphone's
/// truth is it plus the tap offset, from the relay's own time stamps, judged only when the sounds agree within
/// `AudioShift.limit`, as a slip may move it mid-run.
public enum RelayDelay {
    /// The median delay, nil when none was copied or they spread more than the limit; and their spread.
    public static func measure(onsets: [Double], copies: [Double]) -> (delay: Double?, spread: Double) {
        let delays = zip(copies, onsets).map { $0 - $1 }.sorted()
        guard let low = delays.first, let high = delays.last else { return (nil, 0) }
        return (high - low <= AudioShift.limit ? delays[delays.count / 2] : nil, high - low)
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
