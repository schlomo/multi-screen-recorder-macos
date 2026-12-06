import Foundation

/// Which of the click line-up and lip sync of the recording after `calibration` are skipped as the rig's, and why
/// (docs/design/vm-test-devices.md, "Rig-skipped recording, extra recordings"). A recorder fault found before (no audio
/// in the system audio file, no flash helper output) fails regardless and is not decided here.
public struct RecordingAudioSkip: Equatable, Sendable {
    /// Why the click line-up is not judged; nil when judged.
    public var clickLineUp: String?
    /// Why lip sync is not judged; nil when judged.
    public var lipSync: String?
    /// The evidence is the recording's own, which an extra recording may cure, not the last calibration run's.
    public var byTheRecording: Bool

    public init(clickLineUp: String?, lipSync: String?, byTheRecording: Bool) {
        self.clickLineUp = clickLineUp
        self.lipSync = lipSync
        self.byTheRecording = byTheRecording
    }

    /// `relaySpread`: how far apart the relay's sounds' delays lay during the recording (nil: no relay);
    /// `marksHeard`: the relay's tap heard the marks before the recording alike; `movedClick`: a click of the system
    /// audio file moved apart from the others; `rigMoved`: the relay's stamps or the tap offset show the VM's audio moved.
    public static func decide(lastRunSkipped: String?, relaySpread: Double?, marksHeard: Bool, movedClick: String?, rigMoved: Bool)
        -> RecordingAudioSkip {
        if let lastRunSkipped {
            let why = "the last calibration run's microphone not judged (\(lastRunSkipped))"
            return RecordingAudioSkip(clickLineUp: why, lipSync: why, byTheRecording: false)
        }
        // The relay's copies are the loopback device's clicks: a varied delay moves what both checks compare.
        if let relaySpread, relaySpread > AudioShift.limit {
            let why = String(format: "the relay's sounds' delays varied %.1f ms during the recording", relaySpread * 1000)
            return RecordingAudioSkip(clickLineUp: why, lipSync: why, byTheRecording: true)
        }
        // Only the click line-up needs the tap offset the marks measure.
        if !marksHeard {
            return RecordingAudioSkip(clickLineUp: "the audio relay's tap did not hear its marks alike (marks-recording.out)", lipSync: nil,
                                      byTheRecording: true)
        }
        if let movedClick, rigMoved {
            let why = "the VM's audio shifted during the recording (\(movedClick); the relay's stamps or the tap offset moved too)"
            return RecordingAudioSkip(clickLineUp: why, lipSync: why, byTheRecording: true)
        }
        return RecordingAudioSkip(clickLineUp: nil, lipSync: nil, byTheRecording: false)
    }
}
