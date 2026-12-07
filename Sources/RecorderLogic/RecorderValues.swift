/// The recorder's values (*data*, docs/design/recorder.md): starting points,
/// calibrated at the v1 gate. Everything that counts frames derives from
/// `framesPerSecond`.
public enum RecorderValues {
    /// The tick grid's rate and the timecode's: every screen file has this
    /// many frames per second (D11, D21).
    public static let framesPerSecond = 30
    /// How long ticks may wait for a writer that is not ready before its
    /// video file ends with `screen file writer fell behind` or `camera file
    /// writer fell behind`, and how long the waiting ticks and the last guide
    /// track samples are written at a video file's end (D53).
    public static let videoFileLateTickSeconds = 6
    /// How long audio waits: guide track samples for a screen file's
    /// writer, a screen file's last mix for its sources' sound up to the
    /// video's end, and an audio file's samples for its writer, also at its end.
    public static let audioWaitBoundSeconds = 2
    /// How long Stop waits for an audio source's own teardown, after its file is finalized: ScreenCaptureKit's
    /// stop hung 15 s in replayd once, and the recording must not wait for that.
    public static let audioSourceStopBound = Duration.seconds(2)
    /// The fragment length of every file: a crash loses at most this much of an audio file, and up to
    /// `guideTrackDelay` more of a video file, its fragment waiting for its guide samples (D80).
    public static let fragmentSeconds = 2
    /// How long a source that fails (a screen, a camera, an audio source or file) may stay not captured before
    /// its problem calls to action: most come back by themselves (D84).
    public static let unrecoveredAfter = Duration.seconds(10)
    /// How long a screen must stay unchanged before its stream starts or
    /// starts again.
    public static let settleTime = Duration.seconds(1)
    /// How long a screen's frames may keep failing the screen check in a
    /// row, outside the settle time, before its screen file ends.
    public static let screenCheckFailureSeconds = 1
    /// The wait before a failed stream is started again, doubling up to the longest.
    public static let firstRestartDelay = Duration.seconds(1)
    public static let longestRestartDelay = Duration.seconds(10)
    /// A screen's or camera's writer that fails starts a new file at once, unless it fails again within this
    /// long of that restart: then it backs off as a failed stream does, so a broken encoder cannot loop (D88).
    public static let writerFailedAgainWithin = Duration.seconds(10)
    /// How long a camera's capture may wait for its first frame, an iPhone's
    /// (Continuity Camera) longer, and then between frames, before its
    /// stream counts as failing; no frame for `cameraStallLimit` is a stall,
    /// the file going on (D74).
    public static let cameraFirstFrameLimit = Duration.seconds(5)
    public static let continuityCameraFirstFrameLimit = Duration.seconds(10)
    public static let cameraFrameGapLimit = Duration.seconds(10)
    public static let cameraStallLimit = Duration.seconds(2)
    /// The seconds within which the audio delays of the audio inputs the "Audio inputs" guide track mixes lie
    /// of each other, early or late: the most the mix shifts an input; an input outside the largest such set is
    /// not mixed (D80, D90).
    public static let guideTrackSyncLimit = 0.8
    /// The largest a camera file is: a camera's box is the recording
    /// resolution's limited to this, turned upright for a portrait format (D74).
    public static let cameraLargestSize = FrameSize(width: 1920, height: 1080)
    /// How long after its middle a camera file's tick waits for a frame captured after its middle (D74).
    public static let cameraDecisionDelay = Duration.milliseconds(500)
    /// The common start is not before this, nor before every source expected before it has delivered (D94).
    public static let commonStartMinimum = Duration.seconds(3)
    /// The common start is by this at the latest; a source not up yet starts its file when it delivers (D94).
    public static let commonStartMaximum = Duration.seconds(10)
    /// How often a recording asks the start gate whether the common start has passed, for the start cues.
    public static let commonStartPollInterval = Duration.milliseconds(100)
    /// The wait limit: how long a calibration run's recording may run before its signals, at `msr calibrate`'s prompt or
    /// in the wizard's camera preview: about 6 GB an hour go to the boot volume's temporary folder, so a forgotten wait stops (D94).
    public static let calibrationWaitLimit = Duration.seconds(10 * 60)
    /// How long after its picture of the stop moment a camera on full calibration still records, for that picture to arrive.
    public static let cameraEndMargin = Duration.milliseconds(200)
    /// The Core Audio UID of a laptop's internal microphone: the only audio input a closed lid leaves out (the
    /// headset jack's input, `BuiltInHeadphoneInputDevice`, still works with the lid closed).
    public static let internalMicrophoneUID = "BuiltInMicrophoneDevice"
    /// How long after its sound of the stop moment an audio input still records, for that sound to arrive (D94).
    public static let audioEndMargin = Duration.milliseconds(200)
    /// How much of an audio source's sound is held until the common start, for its first tick (D94).
    public static let audioHeldBeforeTheCommonStart = Duration.seconds(1)
    /// How often the free space in the recording folder is checked.
    public static let freeSpaceCheckInterval = Duration.seconds(5)
    /// The longest detail lines wait in memory before the recording log gets them (D64).
    public static let recordingLogFlushInterval = Duration.seconds(10)
    /// How far a frame's screen rectangle may differ from its screen's
    /// bounds, in points, and still pass the screen check: the two are
    /// whole points, so this only absorbs rounding.
    public static let screenCheckTolerancePoints = 0.5

    public static let lateTickBound = videoFileLateTickSeconds * framesPerSecond
    public static let screenCheckFailuresInARow = screenCheckFailureSeconds * framesPerSecond
}
