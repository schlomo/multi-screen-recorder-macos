import Foundation

/// What the driver does to the test camera while a recording runs.
public enum CameraAction: Sendable, Equatable {
    /// The driver sends no frame for this long.
    case stall(seconds: Double)
    /// The driver holds its frames back this long, then sends them at once with their own stamps, late.
    case holdBack(seconds: Double)
    /// The camera vanishes and comes back, held as the request says.
    case vanish(VanishRequest)
    /// The camera is turned: its picture is held the other way, boxed in the format it runs in.
    case turn(to: CameraHolding)
    /// Another app (the driver) opens the camera in its other format.
    case takeOver
}

/// A camera's files and events a recording must hold, each time in a window from what the driver did (seconds after
/// the recording's start).
public struct CameraExpectation: Sendable, Equatable {
    public struct File: Sendable, Equatable {
        public var frameSize: [Int]
        public var starts: ClosedRange<Double>
        /// Nil: it runs to the stop.
        public var ends: ClosedRange<Double>?

        public init(frameSize: [Int], starts: ClosedRange<Double>, ends: ClosedRange<Double>? = nil) {
            self.frameSize = frameSize
            self.starts = starts
            self.ends = ends
        }
    }

    public struct Event: Sendable, Equatable {
        public var event: String
        public var at: ClosedRange<Double>

        public init(event: String, at: ClosedRange<Double>) {
            self.event = event
            self.at = at
        }
    }

    public var uniqueID: String
    public var name: String
    public var files: [File]
    public var events: [Event]
    /// The picture delay its files must carry, applied (`calibration` `full`); nil: none (`basic`).
    public var pictureDelay: Double?

    public init(uniqueID: String, name: String, files: [File], events: [Event] = [], pictureDelay: Double? = nil) {
        self.uniqueID = uniqueID
        self.name = name
        self.files = files
        self.events = events
        self.pictureDelay = pictureDelay
    }

    /// A camera recorded from the common start to the stop, with no event.
    public static func whole(_ device: TestCameraProtocol.Device, frameSize: ScreenSize = TestCameraProtocol.landscape,
                             latestStart: Double, pictureDelay: Double? = nil) -> CameraExpectation {
        CameraExpectation(uniqueID: device.uniqueID, name: device.name,
                          files: [File(frameSize: [frameSize.width, frameSize.height], starts: 0...latestStart)], pictureDelay: pictureDelay)
    }

    /// The test camera's files and events after the driver's actions, the camera held so at the start: the
    /// recorder turns a camera boxed at its start before its first file (D76), so the first file is in the holding's
    /// orientation. The windows follow the recorder's design (recorder.md, "Cameras"), restated in
    /// `EndToEndValues.CameraTimes`.
    public static func fed(startsHeld: CameraHolding, actions: [(times: ChangeTimes, action: CameraAction)], latestStart: Double,
                           tolerance: Double) -> CameraExpectation {
        let times = EndToEndValues.CameraTimes.self
        func size(_ holding: CameraHolding) -> [Int] {
            let format = TestCameraProtocol.formats[holding.formatIndex]
            return [format.width, format.height]
        }
        func window(_ from: Double, _ to: Double) -> ClosedRange<Double> { (from - tolerance)...(to + tolerance) }
        var files = [File(frameSize: size(startsHeld), starts: 0...latestStart)]
        var events: [Event] = []
        var holding = startsHeld
        var takenOver = false
        func endAndStart(_ ends: ClosedRange<Double>, _ frameSize: [Int], starts: ClosedRange<Double>) {
            files[files.count - 1].ends = ends
            files.append(File(frameSize: frameSize, starts: starts))
        }
        for (change, action) in actions {
            let asked = change.asked, done = change.done
            switch action {
            case .stall(let seconds):
                events.append(Event(event: "camera stalled", at: window(asked + times.stall, done + times.stall + times.check)))
                if seconds < times.frameGap {
                    events.append(Event(event: "camera stall ended", at: window(asked + seconds, done + seconds + times.check)))
                } else {
                    let failed = window(asked + times.frameGap, done + times.frameGap + times.check)
                    events.append(Event(event: "camera stream failed", at: failed))
                    endAndStart(failed, files[files.count - 1].frameSize,
                                starts: window(asked + seconds, done + seconds + times.restart + times.startCheck + times.firstFrame))
                }
            case .holdBack:
                break
            case .vanish(let request):
                let back = Double(request.milliseconds) / 1000
                let gone = window(asked, asked + times.check)
                events.append(Event(event: "camera disconnected", at: gone))
                let connected = window(asked + back, done + times.check)
                events.append(Event(event: "camera connected", at: connected))
                holding = request.reappearsHeld
                files[files.count - 1].ends = gone
                files.append(File(frameSize: size(holding),
                                  starts: (connected.lowerBound + times.settle)...(connected.upperBound + times.settle + times.startCheck + times.firstFrame)))
            case .turn(let to):
                guard to != holding, !takenOver else { continue }
                holding = to
                let turned = window(asked + times.confirm + times.settle, done + times.orientationCheck + times.confirm + times.check + times.settle)
                events.append(Event(event: "camera orientation changed", at: turned))
                let next = files[files.count - 1].frameSize.reversed() as [Int]
                endAndStart(turned, next, starts: turned.lowerBound...(turned.upperBound + times.firstFrame))
            case .takeOver:
                takenOver = true
                let changed = window(asked + times.settle, done + times.settle + times.check)
                events.append(Event(event: "camera frame size changed", at: changed))
                endAndStart(changed, files[files.count - 1].frameSize.reversed(), starts: changed.lowerBound...(changed.upperBound + times.firstFrame))
            }
        }
        return CameraExpectation(uniqueID: TestCameraProtocol.camera.uniqueID, name: TestCameraProtocol.camera.name, files: files, events: events)
    }
}
