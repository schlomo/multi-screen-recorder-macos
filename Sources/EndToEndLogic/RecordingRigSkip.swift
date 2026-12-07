import Foundation

/// Which of the click line-up and the played clicks (`PlayedClicks`) of the recording after `calibration` are skipped as the rig's, and why
/// (docs/design/vm-test-devices.md, "Rig-skipped recording, extra recordings"). A missing audio file or a system audio
/// file without audio (the recorder's) or of the flash helper's output fails the click line-up first, never a skip.
public struct RecordingRigSkip: Equatable, Sendable {
    /// Why the click line-up is not judged; nil when judged.
    public var clickLineUp: String?
    /// Why the played clicks are not judged; nil when judged.
    public var playedClicks: String?
    /// The evidence is the recording's own, which an extra recording may cure, not the last calibration run's.
    public var byTheRecording: Bool
    /// The fault the click line-up fails on, neither judged nor skipped; nil when none.
    public var failure: String?

    public init(clickLineUp: String?, playedClicks: String?, byTheRecording: Bool, failure: String? = nil) {
        self.clickLineUp = clickLineUp
        self.playedClicks = playedClicks
        self.byTheRecording = byTheRecording
        self.failure = failure
    }

    /// Why the recording's checks are not judged when the last calibration run's microphone was not.
    public static func lastRunReason(_ skipped: String) -> String { "the last calibration run's microphone not judged (\(skipped))" }

    /// `fault`: what is wrong with the system audio file or the flash helper's output, if anything; `relaySpread`: how far apart the relay's sounds' delays lay during the recording (nil: no relay);
    /// `marksHeard`: the relay's tap heard the marks before the recording alike; `movedClick`: a click of the system
    /// audio file moved apart from the others; `rigMoved`: the relay's stamps or the tap offset show the VM's audio moved.
    public static func decide(fault: String?, lastRunSkipped: String?, relaySpread: Double?, marksHeard: Bool, movedClick: String?,
                              rigMoved: Bool) -> RecordingRigSkip {
        // The relay's copies are the loopback device's clicks: a varied delay moves what both checks compare.
        let varied = relaySpread.flatMap {
            $0 > AudioShift.limit ? String(format: "the relay's sounds' delays varied %.1f ms during the recording", $0 * 1000) : nil
        }
        if let fault {
            return RecordingRigSkip(clickLineUp: nil, playedClicks: lastRunSkipped.map(lastRunReason) ?? varied, byTheRecording: false,
                                    failure: fault)
        }
        if let lastRunSkipped {
            let why = lastRunReason(lastRunSkipped)
            return RecordingRigSkip(clickLineUp: why, playedClicks: why, byTheRecording: false)
        }
        if let varied {
            return RecordingRigSkip(clickLineUp: varied, playedClicks: varied, byTheRecording: true)
        }
        // Only the click line-up needs the tap offset the marks measure; the played clicks need none.
        if !marksHeard {
            return RecordingRigSkip(clickLineUp: "the audio relay's tap did not hear its marks alike (marks-recording.out)", playedClicks: nil,
                                      byTheRecording: true)
        }
        if let movedClick, rigMoved {
            let why = "the VM's audio shifted during the recording (\(movedClick); the relay's stamps or the tap offset moved too)"
            return RecordingRigSkip(clickLineUp: why, playedClicks: why, byTheRecording: true)
        }
        return RecordingRigSkip(clickLineUp: nil, playedClicks: nil, byTheRecording: false)
    }
}
