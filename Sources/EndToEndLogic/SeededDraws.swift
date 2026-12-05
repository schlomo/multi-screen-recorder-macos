import Foundation

/// The random draws of a run (the owner: "Vary the camera and microphone delays to prevent tests latching on to fixed
/// test data"): every draw comes from the run's seed, which the run log and each scenario's line give, so
/// `--seed <n>` replays a run exactly. Each scenario draws from its own stream, the seed mixed with its name, so a
/// scenario run alone with the seed draws what it drew in the whole run. SplitMix64: the same numbers on every Mac.
public struct SeededDraws: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    /// The stream of the scenario (or the calibration run) named so.
    public init(seed: UInt64, stream name: String) {
        // FNV-1a of the name: stable across runs, unlike Swift's own hashing.
        let mixed = name.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }
        self.init(seed: seed ^ mixed)
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A value drawn evenly from the range, rounded to three decimals (a millisecond for a time) so the log shows what was used.
    public mutating func rounded(in range: ClosedRange<Double>) -> Double {
        (Double.random(in: range, using: &self) * 1000).rounded() / 1000
    }
}
