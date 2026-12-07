/// One row of a calibration run's result (D94), in the wizard and in `msr calibrate`'s output: a recorded camera's
/// picture, an audio input's sound or the system audio's, its delay when kept, how many signals agreed and what came of it.
public struct CalibrationResultRow: Equatable, Sendable {
    public static let columns = ["Source", "Delay", "Agree", "Result"]
    /// Delay of a value not kept, and Agree where no signal could be looked for.
    static let none = "–"

    public enum Result: Equatable, Sendable {
        case calibrated
        /// The system audio's delay is within a frame of the screens'.
        case inSyncWithTheScreens
        /// No flash seen, or no calibration tone heard.
        case noSignal
        /// Fewer than `CalibrationAnalysis.signalsNeeded` agree, or two largest groups of a camera's flashes lie at
        /// different delays (`CalibrationAnalysis.Agreement.ambiguous`), whatever their size.
        case disagree
        /// A camera's picture follows the flashes at two delays: a reaction (a blink, a move) or a second, lagging screen.
        case flashesAtTwoDelays
        /// The regions of a camera's picture following the flashes first do not follow them together: someone moving at
        /// some flashes, or a camera at 10 to 15 frames per second or smoothing its frames.
        case flashesUneven
        /// The signals agree on this delay, outside what a calibration run keeps.
        case notPlausible(Double)
        /// No calibration tone was played: the sound output is not built in or wired.
        case noTonePlayed
        /// A camera's file is missing or cannot be read.
        case noPictureRecorded
        /// No screen file was recorded, so a camera or the system audio has nothing to compare with: for the system audio a
        /// recording at the recording resolution None, for a camera a screen recording that failed.
        case noScreenRecorded
        /// A screen file could not be read, so a camera or the system audio has nothing to compare with.
        case screenFileUnreadable
        /// The screen files show fewer than `CalibrationAnalysis.signalsNeeded` flashes, so a camera or the system audio
        /// cannot agree on a delay against them.
        case tooFewScreenFlashes
        /// A camera: the earliest and the latest screen file show the flashes more than `CalibrationAnalysis.oneFrameAtMost`
        /// frames apart (`CalibrationAnalysis.screensApart`), so which screen it sees decides its delay.
        case screensApart
        /// An audio file is missing or cannot be read.
        case noSoundRecorded
        /// An audio source was recorded but has no file: it delivered no sound.
        case noSoundCame
    }

    public var source: SourceCell
    /// The largest group of agreeing signals; nil when none was found.
    public var agreement: CalibrationAnalysis.Agreement?
    /// How many signals were looked for; nil when none could be.
    public var signals: Int?
    public let result: Result
    /// A camera's frame rate when it is below the recording's: a camera not calibrated may not calibrate at that rate.
    public var slowFramesPerSecond: Double?

    /// A source whose signals were looked for, judged by its agreement and the values a calibration run keeps.
    public init(source: SourceCell, agreement: CalibrationAnalysis.Agreement?, signals: Int, range: ClosedRange<Double>) {
        self.source = source
        self.agreement = agreement
        self.signals = signals
        result = if let agreement, CalibrationAnalysis.accepts(agreement, within: range) {
            source.kind == .systemAudio && abs(agreement.delay) <= CalibrationAnalysis.agreementOfFrameTimes ? .inSyncWithTheScreens : .calibrated
        } else if let agreement {
            agreement.agreeing < CalibrationAnalysis.signalsNeeded || agreement.ambiguous ? .disagree : .notPlausible(agreement.delay)
        } else {
            .noSignal
        }
    }

    /// A camera refused before its flashes' agreement is judged (see `CalibrationAnalysis.flashSignal`): its result is
    /// the refusal's, whatever its chosen brightness's `agreement`, which is only shown; its delay is never kept.
    public init(source: SourceCell, refusal: CalibrationAnalysis.Refusal.Kind, agreement: CalibrationAnalysis.Agreement?, signals: Int) {
        self.source = source
        self.agreement = agreement
        self.signals = signals
        result = switch refusal {
        case .noSignal: .noSignal
        case .flashesAtTwoDelays: .flashesAtTwoDelays
        case .flashesUneven: .flashesUneven
        }
    }

    /// A source none of whose signals could be looked for.
    public init(source: SourceCell, result: Result) {
        self.source = source
        agreement = nil
        signals = nil
        self.result = result
    }

    /// The delay kept: nil unless calibrated.
    public var keptDelay: Double? {
        switch result {
        case .calibrated, .inSyncWithTheScreens: agreement?.delay
        default: nil
        }
    }

    public var delayText: String { keptDelay.map { "\(Self.ms($0)) ms" } ?? Self.none }

    /// "10 of 10"; for a value not kept its largest group, "0 of 10" when none was found.
    public var agreeText: String { signals.map { "\(agreement?.agreeing ?? 0) of \($0)" } ?? Self.none }

    public var resultText: String {
        let slowHint = switch (result, slowFramesPerSecond) {
        case (.noSignal, let rate?), (.disagree, let rate?), (.flashesAtTwoDelays, let rate?), (.flashesUneven, let rate?):
            String(format: "; at %g frames per second it may not calibrate", (rate * 10).rounded() / 10)
        default: ""
        }
        return resultTextWithoutHint + slowHint
    }

    private var resultTextWithoutHint: String {
        let isCamera = source.kind == .camera
        return switch result {
        case .calibrated: "calibrated"
        case .inSyncWithTheScreens: "in sync with the screens"
        case .noSignal where isCamera: "saw no flash: turn it so it sees a screen, or hold a white sheet of paper in front of it"
        case .noSignal where source.kind == .systemAudio: "heard no calibration tone"
        case .noSignal: "heard no calibration tone: is it on and can it hear the speaker?"
        case .disagree: isCamera ? "saw too few flashes at one delay: hold a white sheet of paper in front of it and calibrate again" : "the calibration tones disagree: calibrate again"
        case .flashesAtTwoDelays: "saw the flashes at two delays: keep still, keep a second screen out of view and calibrate again"
        case .flashesUneven: "saw the flashes unevenly: keep still and calibrate again"
        case .notPlausible(let delay): "not plausible (\(Self.ms(delay)) ms): calibrate again"
        case .noTonePlayed: "no calibration tone played: the sound output is not built in or wired"
        case .noPictureRecorded: "no picture recorded: calibrate again"
        // A camera is recorded only with a screen, so for it every screen recording failed.
        case .noScreenRecorded: isCamera ? "the screen recording failed: calibrate again" : "no screen recorded to compare with"
        case .screenFileUnreadable: "a screen file could not be read: calibrate again"
        case .tooFewScreenFlashes: "the screen files show too few flashes: calibrate again"
        case .screensApart: "the screens flashed too far apart: calibrate again"
        case .noSoundRecorded: "no sound recorded: calibrate again"
        case .noSoundCame where source.kind == .systemAudio: "no sound came: calibrate again"
        case .noSoundCame: "no sound came: is it on?"
        }
    }

    /// A cell per column, Source as text.
    public var cells: [String] { [source.text, delayText, agreeText, resultText] }

    /// What `msr calibrate` prints: the rows under the header, their columns aligned.
    public static func text(_ rows: [CalibrationResultRow]) -> String {
        let table = [columns] + rows.map(\.cells)
        let widths = columns.indices.map { column in table.map { $0[column].count }.max() ?? 0 }
        func line(_ cells: [String]) -> String {
            let last = cells.count - 1
            return (cells.indices.dropLast().map { padded(cells[$0], widths[$0]) } + [cells[last]]).joined(separator: "  ")
        }
        let rule = String(repeating: "─", count: widths.reduce(0, +) + 2 * (widths.count - 1))
        return ([line(columns), rule] + rows.map { line($0.cells) }).joined(separator: "\n") + "\n"
    }

    private static func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }
}
