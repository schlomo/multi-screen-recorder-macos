/// The recording's test microphone against the flash helper (docs/design/vm-test-devices.md): each click of the
/// loopback device's file, placed by `recording.json`'s `started` and the file's `start`, against when the helper
/// played it. The loopback device's calibrated value takes the relay delay and the tap offset out, so a click lands
/// where it played.
public enum PlayedClicks {
    /// Why the clicks `heard` fail against those the helper played, every second from `toneStart` until it was stopped
    /// after the recording (times of day); nil when each lies within `microphoneCalibrationTolerance` either way of
    /// the nearest played one.
    public static func failure(heard: [Double], toneStart: Double) -> String? {
        let played = (0...max(0, Int(((heard.max() ?? toneStart) - toneStart).rounded(.up)) + 1)).map { toneStart + Double($0) }
        let offsets = SignalAnalysis.clickOffsets(heard, played).map { -$0 }
        let found = "\(offsets.count) of \(heard.count) clicks lie within half a second of a played one"
        guard offsets.count >= EndToEndValues.lineUpLeast else { return "\(found), fewer than \(EndToEndValues.lineUpLeast)" }
        guard offsets.count == heard.count else { return found }
        guard let index = offsets.firstIndex(where: { abs($0) > EndToEndValues.microphoneCalibrationTolerance }) else { return nil }
        return String(format: "click %d of %d lies %+.1f ms from when it played, outside half a frame either way",
                      index + 1, offsets.count, offsets[index] * 1000)
    }
}
