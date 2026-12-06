import AVFoundation
@preconcurrency import CoreMediaIO
import EndToEndLogic
import Foundation
@preconcurrency import ScreenCaptureKit

/// Feeds the test camera (docs/design/vm-test-devices.md): every 1/30 s it writes a feed frame
/// stamped t into the camera's input stream that shows the VM's screen as it was at t − D, the feed delay,
/// captured through ScreenCaptureKit screenshots, with the feed frame's number stamped in (`FrameCounter`). The scene's troubles are
/// in the frames: a stall sends nothing, frames held back arrive late with their own stamps, a camera held portrait
/// boxes its picture, and a scene effect (`SceneEffect`) changes the picture.
final class TestCameraFeed: @unchecked Sendable {
    /// The screen as the feed captures it: small, as the camera's picture only needs its brightness and shapes.
    static let captureSize = ScreenSize(width: 640, height: 360)
    /// How much of the screen's past the feed keeps, beyond the longest feed delay.
    static let keptSeconds = 1.0
    static let frameInterval = 1.0 / Double(TestCameraProtocol.framesPerSecond)

    let feedDelay: Double
    private let lock = NSLock()
    private var captured: [(time: Double, luma: [UInt8], chroma: [UInt8])] = []
    private var flashes = FlashTrail()
    /// The capture time of the screen the latest feed frame showed.
    private var lastShown = -Double.infinity
    private var flashFeedFrameList: [Int] = []
    private var holding: CameraHolding
    private var effect: SceneEffect?
    private var stallUntil = -Double.infinity
    private var holdBackUntil = -Double.infinity
    private var heldBack: [CMSampleBuffer] = []
    private var camera: TestCameraDevice?
    private var sink: (feed: CMIOObjectID, input: CMIOStreamID, queue: CMSimpleQueue)?
    private var pools: [String: CVPixelBufferPool] = [:]
    private var running = true
    private(set) var feedFrames = 0
    /// How many feed frame numbers the feed has been through: the frames it sent or tried to send and those it skipped
    /// when it fell behind (`feedFrames` counts only the first).
    private(set) var feedFrameNumbers = 0
    private(set) var sent = 0
    /// The feed frames the feed did not send, though no trouble asked it to: it fell behind, or its frame could not be made
    /// or queued (`FrameCounter.check` makes a repeat or gap at them a detail line, not a failure; `FrameCounter.tooFewSent` bounds how many).
    private var unsentFeedFrames: Set<Int> = []
    var unsent: Set<Int> { lock.withLock { unsentFeedFrames } }
    /// How many screen frames the feed captured.
    private(set) var captures = 0
    /// How many feed frames showed no new screen frame: with one screenshot per feed frame, each should show its own.
    private(set) var feedFramesWithoutNew = 0
    private let capture: ScreenFeed
    private var thread: Thread?
    private var startedAt = 0.0

    init(feedDelay: Double, holding: CameraHolding = .landscape, effect: SceneEffect? = nil) throws {
        self.feedDelay = feedDelay
        self.holding = holding
        self.effect = effect
        capture = ScreenFeed(size: Self.captureSize, feedDelay: feedDelay)
        capture.frame = { [weak self] time, luma, chroma in self?.keep(time: time, luma: luma, chroma: chroma) }
        try capture.start()
        try openSink()
    }

    /// The host clock in seconds, the clock of every frame's stamp.
    static func now() -> Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    /// The flashes the feed saw in its screen capture, as times of day (seconds since midnight, local): for the run
    /// log, beside the flashes the recorder's files show.
    var flashesSeen: [Double] { Self.timesOfDay(flashesSeenHostTimes) }
    /// The same on the host clock, as the flash helper tells its tone's start.
    var flashesSeenHostTimes: [Double] { lock.withLock { flashes.onsets } }
    /// Each screenshot's capture time on the host clock.
    var screenshotTimes: [Double] { lock.withLock { screenshotList } }
    private var screenshotList: [Double] = []

    /// Takes the screenshots back to back around each of `clicks` (host clock, `ScreenshotPace`).
    func screenshotsDense(around clicks: [Double]) { capture.clicks = clicks }

    /// The feed frames that first showed a flash the feed saw: their frame counters mark the flashes in the camera's file
    /// whatever a scene effect does to its picture.
    var flashFeedFrames: [Int] { lock.withLock { flashFeedFrameList } }

    /// When those feed frames are stamped, as times of day.
    var flashFeedFrameStamps: [Double] { Self.timesOfDay(flashFeedFrames.map { startedAt + Double($0) * Self.frameInterval }) }

    private static func timesOfDay(_ hostTimes: [Double]) -> [Double] {
        let now = Date(), host = Self.now()
        let midnight = Calendar.current.startOfDay(for: now)
        return hostTimes.map { now.addingTimeInterval($0 - host).timeIntervalSince(midnight) }
    }

    func start() {
        startedAt = (Self.now() / Self.frameInterval).rounded(.up) * Self.frameInterval + Self.frameInterval
        let thread = Thread { [self] in run() }
        thread.qualityOfService = .userInteractive
        thread.start()
        self.thread = thread
    }

    func stop() {
        lock.withLock { running = false }
        capture.stop()
        closeSink()
    }

    // MARK: Troubles

    /// Sends nothing for `seconds` from now.
    func stall(for seconds: Double) { lock.withLock { stallUntil = Self.now() + seconds } }

    /// Holds every frame back for `seconds` from now, then sends them at once with their own stamps, late.
    func holdBack(for seconds: Double) { lock.withLock { holdBackUntil = Self.now() + seconds } }

    /// Turns the camera: from the next feed frame its picture is the other orientation's.
    func hold(_ holding: CameraHolding) { lock.withLock { self.holding = holding } }

    /// Makes the camera vanish for the request's time; returns once it is listed again.
    func vanish(_ request: VanishRequest) throws {
        guard let device = lock.withLock({ camera }) else { throw DriverError("the test camera is not listed") }
        try device.vanish(request)
        lock.withLock {
            camera = nil
            holding = request.reappearsHeld
        }
        // Core Media I/O updates its device list through the main run loop, which runs while the driver waits here.
        let deadline = Date().addingTimeInterval(Double(request.milliseconds) / 1000 + 15)
        RunLoop.main.run(until: Date().addingTimeInterval(Double(request.milliseconds) / 1000))
        while Date() < deadline {
            if let back = try TestCameraDevice.find(), back.id != device.id {
                lock.withLock { camera = back }
                return
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        throw DriverError("the test camera did not come back within 15 s of its vanishing")
    }

    // MARK: The feed frames

    private func run() {
        var index = 0
        while lock.withLock({ running }) {
            let t = startedAt + Double(index) * Self.frameInterval
            Self.wait(until: t + 0.001)
            send(at: t, index: index)
            index += 1
            lock.withLock { feedFrameNumbers = index }
            let behind = Int(((Self.now() - startedAt) / Self.frameInterval).rounded(.down))
            if behind > index + 2 {
                lock.withLock { unsentFeedFrames.formUnion(index..<behind) }
                index = behind
                lock.withLock { feedFrameNumbers = index }
            }
        }
    }

    private static func wait(until seconds: Double) {
        let host = CMClockConvertHostTimeToSystemUnits(CMTime(seconds: seconds, preferredTimescale: 1_000_000_000))
        mach_wait_until(host)
    }

    private func send(at t: Double, index: Int) {
        let (stalled, holding, effect, sink, camera, holdBackUntil) = lock.withLock {
            (stallUntil > t, self.holding, self.effect, self.sink, self.camera, self.holdBackUntil)
        }
        lock.withLock { feedFrames += 1 }
        guard !stalled else { return }
        let size = camera?.activeSize() ?? TestCameraProtocol.landscape
        guard let sink, let sample = frame(at: t, index: index, size: size, holding: holding, effect: effect) else {
            lock.withLock { _ = unsentFeedFrames.insert(index) }
            return
        }
        if t < holdBackUntil {
            heldBack.append(sample)
            return
        }
        for late in heldBack + [sample] {
            let element = Unmanaged.passRetained(late).toOpaque()
            if CMSimpleQueueEnqueue(sink.queue, element: element) != noErr {
                Unmanaged<CMSampleBuffer>.fromOpaque(element).release()
                lock.withLock { _ = unsentFeedFrames.insert(Int(((late.presentationTimeStamp.seconds - startedAt) / Self.frameInterval).rounded())) }
            } else {
                lock.withLock { sent += 1 }
            }
        }
        heldBack = []
    }

    /// Feed frame `index`, at `t`: the screen at t − D, as the camera holds it, in a frame of `size`.
    private func frame(at t: Double, index: Int, size: ScreenSize, holding: CameraHolding, effect: SceneEffect?) -> CMSampleBuffer? {
        guard let buffer = pixelBuffer(size) else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        let luma = Plane(base: CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.assumingMemoryBound(to: UInt8.self),
                         width: size.width, height: size.height, rowBytes: CVPixelBufferGetBytesPerRowOfPlane(buffer, 0))
        let chroma = Plane(base: CVPixelBufferGetBaseAddressOfPlane(buffer, 1)!.assumingMemoryBound(to: UInt8.self),
                           width: size.width / 2, height: size.height / 2, rowBytes: CVPixelBufferGetBytesPerRowOfPlane(buffer, 1),
                           sampleBytes: 2)
        luma.fill([CameraPicture.black])
        chroma.fill([CameraPicture.neutralChroma, CameraPicture.neutralChroma])
        let place = CameraPicture.place(holding: holding, frame: size)
        let screenTime = t - feedDelay
        let (shown, second, sinceFlash) = lock.withLock {
            let times = captured.map(\.time)
            let shown = FeedFrameSchedule.shown(at: screenTime, captured: times).map { captured[$0] }
            if let shown, shown.time > lastShown {
                if flashes.onsets.contains(where: { $0 > lastShown && $0 <= shown.time }) { flashFeedFrameList.append(index) }
                lastShown = shown.time
            } else {
                feedFramesWithoutNew += 1
            }
            return (shown,
                    effect?.secondPicture.flatMap { FeedFrameSchedule.shown(at: screenTime - $0.lag, captured: times) }.map { captured[$0].luma },
                    flashes.sinceFlash(at: screenTime))
        }
        if let shown {
            var screen = shown.luma, screenChroma = shown.chroma
            if let second, let weight = effect?.secondPicture?.weight {
                for index in screen.indices { screen[index] = UInt8((1 - weight) * Double(screen[index]) + weight * Double(second[index])) }
            }
            let crop = CameraPicture.crop(holding: holding, capture: Self.captureSize)
            screen.withUnsafeMutableBufferPointer { pixels in
                luma.draw(Plane(base: pixels.baseAddress!, width: Self.captureSize.width, height: Self.captureSize.height,
                                rowBytes: Self.captureSize.width), crop: crop, into: place)
            }
            screenChroma.withUnsafeMutableBufferPointer { pixels in
                chroma.draw(Plane(base: pixels.baseAddress!, width: Self.captureSize.width / 2, height: Self.captureSize.height / 2,
                                  rowBytes: Self.captureSize.width, sampleBytes: 2),
                            crop: PixelRect(x: crop.x / 2, y: crop.y / 2, width: crop.width / 2, height: crop.height / 2),
                            into: PixelRect(x: place.x / 2, y: place.y / 2, width: place.width / 2, height: place.height / 2))
            }
        }
        if let effect {
            let tone = effect.tone(at: t, sinceFlash: sinceFlash)
            if tone != (1, 0) {
                for y in place.y..<(place.y + place.height) {
                    let row = luma.base + y * luma.rowBytes
                    for x in place.x..<(place.x + place.width) { row[x] = SceneEffect.apply(tone, to: row[x]) }
                }
            }
            if let block = effect.block(in: place, at: t, sinceFlash: sinceFlash) { luma.paint(block.rect, block.luma) }
        }
        FrameCounter.stamp(index, into: luma, place: place)
        CVPixelBufferUnlockBaseAddress(buffer, [])

        var description: CMFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: buffer, formatDescriptionOut: &description)
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: TestCameraProtocol.framesPerSecond),
                                        presentationTimeStamp: CMTime(seconds: t, preferredTimescale: 1_000_000_000), decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        guard let description else { return nil }
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: buffer, formatDescription: description,
                                                 sampleTiming: &timing, sampleBufferOut: &sample)
        return sample
    }

    private func pixelBuffer(_ size: ScreenSize) -> CVPixelBuffer? {
        if pools[size.description] == nil {
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
            ]
            var pool: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
            pools[size.description] = pool
        }
        var buffer: CVPixelBuffer?
        guard let pool = pools[size.description], CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess else { return nil }
        return buffer
    }

    private func keep(time: Double, luma: [UInt8], chroma: [UInt8]) {
        let sampled = stride(from: 0, to: luma.count, by: 16).map { Double(luma[$0]) }
        let mean = (sampled.reduce(0, +) / Double(max(sampled.count, 1)) - Double(CameraPicture.black))
            / Double(CameraPicture.white - CameraPicture.black)
        lock.withLock {
            flashes.add(time: time, meanBrightness: mean)
            captured.append((time, luma, chroma))
            screenshotList.append(time)
            captures += 1
            let oldest = time - feedDelay - Self.keptSeconds - (effect?.secondPicture?.lag ?? 0)
            if let keep = captured.firstIndex(where: { $0.time >= oldest }), keep > 1 { captured.removeFirst(keep - 1) }
        }
    }

    // MARK: The camera's input stream

    private func openSink() throws {
        guard let device = try TestCameraDevice.find() else { throw DriverError("the test camera is not listed; run scripts/end-to-end-setup") }
        let feed = try TestCameraDevice.feed()
        var queue: Unmanaged<CMSimpleQueue>?
        var status = CMIOStreamCopyBufferQueue(feed.input, { _, _, _ in }, nil, &queue)
        guard status == noErr, let queue = queue?.takeRetainedValue() else {
            throw DriverError("the test camera feed's input stream gives no queue: OSStatus \(status)")
        }
        status = CMIODeviceStartStream(feed.id, feed.input)
        guard status == noErr else { throw DriverError("the test camera feed's input stream does not start: OSStatus \(status)") }
        lock.withLock {
            camera = device
            sink = (feed.id, feed.input, queue)
        }
    }

    private func closeSink() {
        guard let sink = lock.withLock({ () -> (feed: CMIOObjectID, input: CMIOStreamID, queue: CMSimpleQueue)? in
            defer { self.sink = nil }
            return self.sink
        }) else { return }
        CMIODeviceStopStream(sink.feed, sink.input)
    }
}

/// The VM's main screen through ScreenCaptureKit, each frame's planes copied out with its capture time on the host
/// clock. Screenshots, not a stream: in the VM a stream delivers 3 to 5 frames a second and almost never the flashes,
/// while screenshots come 12 to 40 a second back to back, each stamped 10 to 20 ms before it is handed on
/// (vm-test-devices.md). One per feed frame (`ScreenshotPace.next`), back to back around the clicks.
final class ScreenFeed: @unchecked Sendable {
    let size: ScreenSize
    var frame: ((Double, [UInt8], [UInt8]) -> Void)?
    private let lock = NSLock()
    private var running = false
    private var denseClicks: [Double] = []
    /// The clicks around which the screenshots come back to back.
    var clicks: [Double] {
        get { lock.withLock { denseClicks } }
        set { lock.withLock { denseClicks = newValue } }
    }
    private let stopped = DispatchSemaphore(value: 0)
    private let feedDelay: Double
    /// How many recent screenshots' lateness the lead is the median of: half a second's.
    private static let lateKept = 15

    init(size: ScreenSize, feedDelay: Double) {
        self.size = size
        self.feedDelay = feedDelay
    }

    func start() throws {
        let content = try Self.await { try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) }
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else {
            throw DriverError("ScreenCaptureKit lists no main screen")
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.width = size.width
        configuration.height = size.height
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        configuration.showsCursor = false
        configuration.preservesAspectRatio = false
        try keep(Self.screenshot(filter, configuration))
        lock.withLock { running = true }
        let thread = Thread { [self] in
            var aimed = -Double.infinity, late: [Double] = []
            while lock.withLock({ running }) {
                let now = TestCameraFeed.now(), clicks = self.clicks
                if !ScreenshotPace.isDense(at: now, clicks: clicks) {
                    // The next feed frame's aim not yet taken, asked for early by how late the stamps come, not past
                    // the start of the next back-to-back window.
                    let lead = ScreenshotPace.lead(late: late, interval: TestCameraFeed.frameInterval)
                    aimed = ScreenshotPace.next(atOrAfter: max(now + lead, aimed + TestCameraFeed.frameInterval / 2), feedDelay: feedDelay,
                                                interval: TestCameraFeed.frameInterval)
                    let windowStart = clicks.map { $0 - EndToEndValues.lipSyncDenseBefore }.first { $0 > now }
                    let ask = windowStart.map { min(aimed - lead, $0) } ?? aimed - lead
                    Thread.sleep(forTimeInterval: max(0, ask - TestCameraFeed.now()))
                }
                let asked = TestCameraFeed.now()
                do {
                    late.append(try keep(Self.screenshot(filter, configuration)) - asked)
                    if late.count > Self.lateKept { late.removeFirst() }
                } catch {
                    FileHandle.standardError.write(Data("msr-end-to-end: a screenshot for the test camera failed: \(error)\n".utf8))
                }
            }
            stopped.signal()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() {
        guard lock.withLock({ () -> Bool in defer { running = false }; return running }) else { return }
        stopped.wait()
    }

    private static func screenshot(_ filter: SCContentFilter, _ configuration: SCStreamConfiguration) throws -> CMSampleBuffer {
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: Result<CMSampleBuffer, any Error>?
        SCScreenshotManager.captureSampleBuffer(contentFilter: filter, configuration: configuration) { sample, error in
            result = sample.map { .success($0) } ?? .failure(error ?? DriverError("ScreenCaptureKit gave no screenshot"))
            done.signal()
        }
        done.wait()
        return try result!.get()
    }

    /// Hands on a screenshot timed by its stamp, the host clock; returns the stamp.
    @discardableResult
    private func keep(_ sample: CMSampleBuffer) throws -> Double {
        guard let buffer = CMSampleBufferGetImageBuffer(sample),
              CVPixelBufferGetWidth(buffer) == size.width, CVPixelBufferGetHeight(buffer) == size.height else {
            throw DriverError("a screenshot is not \(size)")
        }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let luma = Self.copy(buffer, plane: 0, width: size.width, height: size.height)
        let chroma = Self.copy(buffer, plane: 1, width: size.width, height: size.height / 2)
        let stamp = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        frame?(stamp, luma, chroma)
        return stamp
    }

    private static func copy(_ buffer: CVPixelBuffer, plane: Int, width: Int, height: Int) -> [UInt8] {
        let base = CVPixelBufferGetBaseAddressOfPlane(buffer, plane)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(buffer, plane)
        var copy = [UInt8](repeating: 0, count: width * height)
        for row in 0..<height { copy.withUnsafeMutableBufferPointer { _ = memcpy($0.baseAddress! + row * width, base + row * rowBytes, width) } }
        return copy
    }

    /// Runs an async call from the driver's synchronous code.
    static func await<T: Sendable>(_ body: @escaping @Sendable () async throws -> T) throws -> T {
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: Result<T, any Error>?
        Task {
            do { result = .success(try await body()) } catch { result = .failure(error) }
            done.signal()
        }
        done.wait()
        return try result!.get()
    }
}

/// Another app taking the test camera over: the driver opens it in the format it does not run in, which the
/// recorder must follow with a new file (recorder.md, "Another app").
final class CameraTakeover {
    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()

    init() throws {
        guard let device = AVCaptureDevice(uniqueID: TestCameraProtocol.camera.uniqueID) else {
            throw DriverError("AVFoundation lists no \(TestCameraProtocol.camera.name)")
        }
        let active = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        guard let other = device.formats.first(where: {
            let size = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            return size.width == active.height && size.height == active.width
        }) else { throw DriverError("\(TestCameraProtocol.camera.name) offers no format turned from \(active.width)x\(active.height)") }
        session.addInput(try AVCaptureDeviceInput(device: device))
        session.addOutput(output)
        session.startRunning()
        // Set once the session runs: its start sets the format its preset wants.
        try device.lockForConfiguration()
        device.activeFormat = other
        device.unlockForConfiguration()
    }

    func stop() {
        if session.isRunning { session.stopRunning() }
    }
}
