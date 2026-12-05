/// The values the recording after `calibration`'s runs is checked against: those the last run saved.
public struct RecordedCalibration: Sendable {
    public private(set) var last: (pictureDelay: Double, audioInputDelay: Double)?

    public init() {}

    public mutating func ran(pictureDelay: Double?, audioInputDelay: Double?) {
        last = pictureDelay.flatMap { picture in audioInputDelay.map { (picture, $0) } }
    }
}
