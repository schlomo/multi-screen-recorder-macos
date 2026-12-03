/// The start cues of a recording started with Start or `msr record`, not of
/// a calibration run: from Start until the common start every recorded
/// screen shows the starting sign, which a screen file shows for up to about
/// 0.2 s at its start (it starts with the frame held from before the common
/// start); at the common start
/// every screen recorded then shows the green dot for `greenDotLength`,
/// which its screen file holds on purpose. A screen added later shows
/// neither. Screens are known by their display ID; times are seconds on
/// any one clock.
public struct StartCues: Equatable, Sendable {
    public enum Cue: Equatable, Sendable {
        case startingSign
        case greenDot
    }

    /// An sRGB colour, each component 0 to 1.
    public struct Colour: Equatable, Sendable {
        public var red, green, blue, alpha: Double
    }

    public static let startingSignText = "Starting the recording…"
    public static let startingSignFontSize = 34.0
    /// A solid dark panel: a translucent one washed out over a bright desktop and its white text vanished.
    public static let startingSignBackground = Colour(red: 0, green: 0, blue: 0, alpha: 0.8)
    public static let startingSignCornerRadius = 18.0
    /// Around the text, horizontally and vertically.
    public static let startingSignPadding = (horizontal: 48.0, vertical: 28.0)
    public static let greenDotDiameter = 56.0
    public static let greenDotColour = Colour(red: 0x3D / 255, green: 0xBE / 255, blue: 0x6B / 255, alpha: 0.9)
    public static let greenDotRingWidth = 3.0
    public static let greenDotRingColour = Colour(red: 1, green: 1, blue: 1, alpha: 0.6)
    public static let shadowRadius = 12.0
    public static let shadowOpacity = 0.35
    /// Seconds from the common start until the green dot is gone, its fades included.
    public static let greenDotLength = 2.0
    public static let greenDotFadeIn = 0.2
    public static let greenDotFadeOut = 0.3

    private enum Phase: Equatable, Sendable {
        case starting(Set<UInt32>)
        case passed(Set<UInt32>, at: Double)
        case stopped
    }

    private var phase: Phase

    /// At Start, `recorded` the screens the recording records.
    public init(recorded: Set<UInt32>) {
        phase = .starting(recorded)
    }

    /// `recorded` the screens recorded at the common start, `now`; once only, and not after `stopped`.
    public mutating func commonStartPassed(recorded: Set<UInt32>, at now: Double) {
        guard case .starting = phase else { return }
        phase = .passed(recorded, at: now)
    }

    public mutating func stopped() {
        phase = .stopped
    }

    /// What the screen shows at `now`, nil for nothing.
    public func cue(on screen: UInt32, at now: Double) -> Cue? {
        switch phase {
        case .starting(let recorded): recorded.contains(screen) ? .startingSign : nil
        case .passed(let recorded, let start): recorded.contains(screen) && now < start + Self.greenDotLength ? .greenDot : nil
        case .stopped: nil
        }
    }
}
