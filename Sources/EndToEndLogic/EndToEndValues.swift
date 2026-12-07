/// The end-to-end tests' tolerances (*data*), calibrated on the first
/// recordings on the owner's Mac (2026-11-19) and to be revisited when a
/// run shows them too tight or too loose.
public enum EndToEndValues {
    /// How far a time in the manifest may be from when the driver saw the
    /// change happen, beyond the settle time, in seconds.
    public static let timeTolerance = 0.5
    /// How long after the stop a recording and its files may end, in
    /// seconds: finalizing every file comes first. Uncalibrated until the
    /// pipeline's first run; each scenario prints its margin for that.
    public static let finalizeAllowance = 3.0
    /// How long a screen waits unchanged before its file starts: the
    /// recorder's settle time (recorder.md), restated here, not read from
    /// the recorder's code.
    public static let settleTime = 1.0
    /// The latest common start of a recording's files, once every source
    /// has delivered (recorder.md, D94), restated here, not read from the
    /// recorder's code.
    public static let latestCommonStart = 10.0
    /// How long after its settle time ends a screen file may start, the
    /// new stream's first frame included: the recorder design's target
    /// (recorder.md, owner's ruling in D63).
    public static let firstFrameLimit = 1.0
    /// How long the driver waits for the screens to settle after a change
    /// before it stops: they settle within about 2.5 s on the runner.
    public static let screensSettleLimit = 15.0
    /// How long the driver waits for the status window's audio rows to be final (`AudioRowsFinal`)
    /// before its screenshots and video, in seconds.
    public static let audioRowsFinalLimit = 90.0
    /// How much less than everything up to the kill's last fragment a
    /// killed file may hold, in seconds.
    public static let killSlack = 0.5
    /// How far behind real time the recorder mixes the guide tracks, in
    /// seconds: a screen file's fragment is written only once its guide
    /// samples arrive, so a killed one holds that much less. The recorder's
    /// `RecorderValues.guideTrackDelay` (recorder.md, D80), restated here,
    /// not read from the recorder's code.
    public static let guideTrackDelay = 1.0
    /// How much of a recording's start the review artifact keeps of one
    /// screen file per scenario and of the loopback device's audio file, in
    /// seconds, cut without re-encoding.
    public static let reviewExcerptSeconds = 5
    /// How far the tone's level may be from what was played, in dB.
    public static let levelTolerance = 1.0
    /// A stretch this far below the tone's level is silent, in dB.
    public static let quietBelowTone = 10.0
    /// How far apart the same click may be in two files, placed by their
    /// timecode, in seconds.
    public static let clickTolerance = 0.005
    /// How far two clicks in one file may be from one second apart.
    public static let clickPeriodTolerance = 0.001
    /// A run of samples this far below the tone's peak is a hole, in the test tone's amplitude
    /// as a fraction: the 1 kHz sine stays below 5 % of its peak for 0.032 ms around a zero
    /// crossing, so a run of at least `holeSeconds` cannot be the tone.
    public static let holeBelowTonePeak = 0.05
    /// The shortest quiet run counted as a hole: one period of the tone.
    public static let holeSeconds = 0.001

    /// The feed delay a run draws for the test camera, in seconds: about the picture delays real cameras show (a
    /// Logitech BRIO about 30 ms, a DJI Osmo Pocket about 145 ms, the owner's Mac, on capture times).
    public static let feedDelays = 0.030...0.300
    /// The audio relay's delay a run draws, in seconds: the loopback device's audio input delay is it and the tap offset.
    /// From 80 ms, well above the relay's own latency (30 to 44 ms), below which it copies nothing.
    public static let relayDelays = 0.080...0.600
    /// The feed and relay delays of `calibration`'s last run, whose values the recording after it uses: at least
    /// 3 frames, so a delay the recording does not apply, or applies twice, moves its flashes or clicks by more than
    /// the line-up's tolerance.
    public static let recordedFeedDelays = 0.100...0.300
    /// The relay's from 0.25 s: the system audio carries the relay's copy of each tone too, and a copy within the
    /// system audio delay's reach (up to 0.2 s) was saved as that delay (0.172 s for a relay of 0.171 s, seed 11).
    public static let recordedRelayDelays = 0.250...0.600
    /// The least of a calibration scenario's checks of `kind` that must be judged, of `runs` runs, so a scenario the
    /// rig skipped proves nothing and fails: every camera run (one without a truth fails on its own); the microphone
    /// runs less 2, as the VM's audio shifted in 1 run of 6 under load (seeds 11, 12 and 20261204, 2026-12-04), and
    /// 1 of a scenario that records, which has 2 to 4 runs (`Scenario.Calibrates.wantsAnExtraRun`); the recording's click line-up and played clicks, one each, where it records.
    public static func leastJudged(_ kind: JudgedCount.Kind, runs: Int, records: Bool) -> Int {
        switch kind {
        case .cameraRuns: runs
        case .microphoneRuns: records ? 1 : runs - 2
        case .clickLineUp, .playedClicks: records ? 1 : 0
        }
    }
    /// The host's 1-minute load above which no VM starts (`HostBusy`): half the owner's Mac's 12 cores. The run whose
    /// relay slipped 109 times, with two mid-run audio shifts, ran while the 5-minute load climbed from 19 to 22;
    /// runs started at 6 or less and left alone judged their microphone in 5 of 6 runs or more (2026-12-04).
    public static let hostLoadLimit = 6.0
    /// How long the host waits for its load to fall to the limit, and how often it looks.
    public static let hostQuietWait = 600.0
    public static let hostLoadPoll = 10.0
    /// A calibration scenario's probe of the VM's audio before it runs: the relay's slips in `probeSeconds` at most
    /// `probeSlipLimit`. Runs that judged their microphone slipped 0 to 4 times in about 25 s, the busy ones 22 to
    /// 109 (2026-12-04): 1 slip in 3 s is the quiet rate's bound, 2 the busy rate's least.
    public static let probeSeconds = 3.0
    public static let probeSlipLimit = 1
    /// How often the probe is tried, `probeRetryWait` apart, before the scenario is not run.
    public static let probeTries = 3
    public static let probeRetryWait = 20.0
    /// The most feed frame numbers the test camera's feed may leave unsent (not sent, or skipped when it fell behind), as
    /// a share of those it went through, for a camera scenario's frame counter to be judged: the unsent ones excuse repeats
    /// and gaps as the rig's, so more would leave a thin record. The `camera` scenario's 12 s are about 377 feed frames:
    /// 7 may be unsent; the run of 2026-12-04 left 2 (0.5 %).
    public static let maxUnsentFeedFrameShare = 0.02
    /// How many extra calibration runs `calibration` makes before its recording, only while nothing has failed and its
    /// last run's microphone is skipped for `rigMoved`, a varied relay delay or marks not heard alike (`RigSkip`) (`Scenario.Calibrates.wantsAnExtraRun`).
    public static let extraCalibrationRuns = 2
    /// How many more recordings `calibration` makes when its recording's click line-up was skipped on the rig's own
    /// evidence and nothing else failed (`Scenario.Calibrates.wantsAnExtraRecording`), with the same calibration.
    public static let extraRecordings = 2
    /// How many calibration runs `calibration-fuzz` makes in one boot of the VM.
    public static let calibrationFuzzRuns = 5
    /// The ranges each scene effect's strength (0 to 1) and time (seconds) are drawn from.
    public static let sceneEffects: [SceneEffect.Kind: (strength: ClosedRange<Double>, seconds: ClosedRange<Double>)] = [
        .motion: (0.5...1.0, 0.8...3.0),
        .flicker: (0.02...0.08, 0...1),
        .reaction: (0.4...1.0, 0.12...0.18),
        .laggingPicture: (0.2...0.5, 0.1...0.4),
        .exposureDip: (0.2...0.5, 0.15...0.4),
        .dark: (0.7...0.9, 0...0),
        .lit: (0.5...0.7, 0...0),
    ]
    /// How close a calibration run's value must be to the truth to count as right: one frame of a 30 fps camera for
    /// the picture delay, half of one for the audio input delay (the owner's words); also how closely a flash and a
    /// click must line up across the files of a recording on full calibration. A millisecond on top for rounding.
    public static let cameraCalibrationTolerance = 1.0 / 30 + 0.001
    public static let microphoneCalibrationTolerance = 1.0 / 60 + 0.001
    /// How far, either way, each flash's feed frame in the recording's camera file may lie from where the feed stamped
    /// it less the picture delay: half a frame, as a frame shows at the tick nearest it and the saved picture delay
    /// carries the camera's half frame (the owner's ruling, 2026-12-06), and a millisecond for rounding.
    public static let cameraPlacementTolerance = 1.0 / 60 + 0.001
    /// How far the screen file's flashes may lie from those the feed saw in its own screenshots: two frames, as a
    /// screenshot may come up to a frame late (before 2026-12-06 up to 1/15 s); the medians of 36 runs lay between −20 and +25 ms (2026-12-04).
    public static let screenFileLagLimit = 2.0 / 30
    /// How long one `msr calibrate` may take, its ready check and about 20 s of flashes included, in seconds.
    public static let calibrationRunLimit = 180.0
    /// The fewest flashes and clicks a line-up must find.
    public static let lineUpLeast = 3
    /// The flashes the driver shows on the main screen while `calibration` records: one this long, every period, each
    /// with a click of the test tone, which clicks every second.
    public static let flashPeriod = 2.0
    public static let flashLength = 0.3
    /// A rise in a file lit longer than this, in seconds, is no flash: the flashes last 0.1 s (`msr calibrate`) or
    /// `flashLength`; when the screens come back at a calibration run's end they stay lit for the second the recording
    /// runs on after the last flash (`afterTheLastFlash`), so the limit lies between.
    public static let flashLongestLit = 0.5
    /// A rise of the feed's screen capture's mean brightness (0 to 1) this large from one frame to the next is a flash.
    public static let flashSeenRise = 0.3

    /// The recorder's camera times (recorder.md, "Cameras"; D74, D76), restated here, not read from the recorder's
    /// code, in seconds: what the windows of a camera's events and files follow.
    public enum CameraTimes {
        /// No frame this long is a stall.
        public static let stall = 2.0
        /// No frame this long is a failing stream.
        public static let frameGap = 10.0
        /// How often the capture looks for frames: the shorter of the first-frame and the stall limit, a quarter.
        public static let check = 0.5
        /// The wait before a failed capture starts again, the first time.
        public static let restart = 1.0
        /// A changed camera's settle time, as a screen's.
        public static let settle = 1.0
        /// How long a capture's start waits to tell the picture's orientation.
        public static let startCheck = 1.0
        /// How often a recording camera's picture is checked for its orientation, and how long a boxed one is confirmed.
        public static let orientationCheck = 5.0
        public static let confirm = 2.0
        /// How long a new file waits for its first frame beyond its window.
        public static let firstFrame = 1.0
    }
    /// The levels each microphone effect is drawn from: the noise's amplitude, the low signal's gain (full scale 1).
    public static let microphoneEffects: [MicrophoneEffect.Kind: ClosedRange<Double>] = [
        .clean: 0...0, .noise: 0.02...0.2, .low: 0.005...0.05, .silence: 0...0,
    ]
}
