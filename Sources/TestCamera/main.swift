// The test camera: a Core Media I/O camera extension, installed only in the end-to-end VM
// (docs/design/vm-test-devices.md). A relay with no logic of its own: frames
// the driver writes into the feed device's input stream go out of the camera's output stream
// unchanged, with the driver's timestamp; while no driver feeds it, the camera sends its own moving
// pattern stamped now. The feed is a device of its own, so the driver feeding it never counts as
// another app using the camera (kCMIODevicePropertyDeviceIsRunningSomewhere).
@preconcurrency import CoreMediaIO
import CoreVideo
import EndToEndLogic
import Foundation
import os

private let usbTransport = 0x7573_6220  // 'usb ', Core Audio's kAudioDeviceTransportTypeUSB
private let virtualTransport = 0x7669_7274  // 'virt'
private let frameDuration = CMTime(value: 1, timescale: TestCameraProtocol.framesPerSecond)
private let vanishProperty = CMIOExtensionProperty(rawValue: TestCameraProtocol.vanishProperty)

private func nanoseconds(_ time: CMTime) -> UInt64 { UInt64(max(0, CMTimeConvertScale(time, timescale: 1_000_000_000, method: .default).value)) }

/// One stream of a device; its calls go to the device, which keeps all state on its queue.
final class StreamSource: NSObject, CMIOExtensionStreamSource, @unchecked Sendable {
    let formats: [CMIOExtensionStreamFormat]
    unowned let device: DeviceSource
    let isSink: Bool
    var stream: CMIOExtensionStream!

    init(formats: [CMIOExtensionStreamFormat], device: DeviceSource, isSink: Bool) {
        self.formats = formats
        self.device = device
        self.isSink = isSink
    }

    var availableProperties: Set<CMIOExtensionProperty> {
        isSink ? [.streamActiveFormatIndex, .streamFrameDuration, .streamSinkBufferQueueSize, .streamSinkBuffersRequiredForStartup]
            : [.streamActiveFormatIndex, .streamFrameDuration]
    }

    func streamProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionStreamProperties {
        let answer = CMIOExtensionStreamProperties(dictionary: [:])
        if properties.contains(.streamActiveFormatIndex) { answer.activeFormatIndex = isSink ? 0 : device.activeFormatIndex }
        if properties.contains(.streamFrameDuration) { answer.frameDuration = frameDuration }
        if properties.contains(.streamSinkBufferQueueSize) { answer.sinkBufferQueueSize = 30 }
        if properties.contains(.streamSinkBuffersRequiredForStartup) { answer.sinkBuffersRequiredForStartup = 1 }
        return answer
    }

    func setStreamProperties(_ streamProperties: CMIOExtensionStreamProperties) throws {
        if !isSink, let index = streamProperties.activeFormatIndex, formats.indices.contains(index) { device.activeFormatIndex = index }
    }

    func authorizedToStartStream(for client: CMIOExtensionClient) -> Bool {
        if isSink { device.sinkClient = client }
        return true
    }

    func startStream() throws { isSink ? device.startSink() : device.startSource() }
    func stopStream() throws { isSink ? device.stopSink() : device.stopSource() }
}

/// A device: a camera with its output stream, or the feed with its input stream, relaying to the camera.
final class DeviceSource: NSObject, CMIOExtensionDeviceSource, @unchecked Sendable {
    let spec: TestCameraProtocol.Device
    let queue = DispatchQueue(label: "test camera")
    var device: CMIOExtensionDevice!
    var source: StreamSource!
    var sink: StreamSource?
    weak var provider: CMIOExtensionProvider?
    /// For the feed: the camera it relays to.
    private let target: DeviceSource?
    private var fed = false
    private var descriptions: [CMFormatDescription] = []
    private var pools: [CVPixelBufferPool] = []
    private var lock = NSLock()
    private var activeFormat = 0
    private var sinkClientValue: CMIOExtensionClient?
    private var sourceRunning = false
    private var sinkRunning = false
    private var patternTimer: DispatchSourceTimer?
    private var patternFrame = 0

    var activeFormatIndex: Int {
        get { lock.withLock { activeFormat } }
        set { lock.withLock { activeFormat = newValue } }
    }

    var sinkClient: CMIOExtensionClient? {
        get { lock.withLock { sinkClientValue } }
        set { lock.withLock { sinkClientValue = newValue } }
    }

    init(_ spec: TestCameraProtocol.Device, provider: CMIOExtensionProvider, feeding target: DeviceSource? = nil) throws {
        self.spec = spec
        self.provider = provider
        self.target = target
        super.init()
        device = CMIOExtensionDevice(localizedName: spec.name, deviceID: UUID(uuidString: spec.uniqueID)!, legacyDeviceID: nil, source: self)
        var formats: [CMIOExtensionStreamFormat] = []
        for size in TestCameraProtocol.formats {
            var description: CMFormatDescription?
            CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                           width: Int32(size.width), height: Int32(size.height), extensions: nil,
                                           formatDescriptionOut: &description)
            var pool: CVPixelBufferPool?
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
            ]
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
            guard let description, let pool else { throw NSError(domain: "TestCamera", code: 1) }
            descriptions.append(description)
            pools.append(pool)
            formats.append(CMIOExtensionStreamFormat(formatDescription: description, maxFrameDuration: frameDuration,
                                                     minFrameDuration: frameDuration, validFrameDurations: nil))
        }
        if target == nil {
            source = StreamSource(formats: formats, device: self, isSink: false)
            source.stream = CMIOExtensionStream(localizedName: "\(spec.name) output", streamID: UUID(), direction: .source,
                                                clockType: .hostTime, source: source)
            try device.addStream(source.stream)
        } else {
            let sink = StreamSource(formats: formats, device: self, isSink: true)
            sink.stream = CMIOExtensionStream(localizedName: "\(spec.name) input", streamID: UUID(), direction: .sink,
                                              clockType: .hostTime, source: sink)
            try device.addStream(sink.stream)
            self.sink = sink
        }
    }

    var availableProperties: Set<CMIOExtensionProperty> {
        spec == TestCameraProtocol.camera ? [.deviceTransportType, .deviceModel, vanishProperty] : [.deviceTransportType, .deviceModel]
    }

    func deviceProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionDeviceProperties {
        let answer = CMIOExtensionDeviceProperties(dictionary: [:])
        if properties.contains(.deviceTransportType) { answer.transportType = spec.isUSB ? usbTransport : virtualTransport }
        if properties.contains(.deviceModel) { answer.model = TestCameraProtocol.model }
        if properties.contains(vanishProperty) {
            answer.setPropertyState(CMIOExtensionPropertyState(value: "" as NSString), forProperty: vanishProperty)
        }
        return answer
    }

    func setDeviceProperties(_ deviceProperties: CMIOExtensionDeviceProperties) throws {
        guard let text = deviceProperties.propertiesDictionary[vanishProperty]?.value as? String else { return }
        guard let request = VanishRequest(text) else { throw NSError(domain: "TestCamera", code: 2) }
        queue.async { self.vanish(request) }
    }

    /// The driver waits for the device to vanish and return and times out when it does not: the cause is logged here, to
    /// the system log the driver saves with a failed scenario (`SystemLog`).
    private static func fail(_ step: String, _ error: Error) {
        Logger(subsystem: TestCameraProtocol.logSubsystem, category: "vanish").error("\(step, privacy: .public) failed: \(error, privacy: .public)")
    }

    /// Removes the device, then adds it again after the request's time, held as it says.
    private func vanish(_ request: VanishRequest) {
        do { try provider?.removeDevice(device) } catch { Self.fail("removing the device", error) }
        sourceRunning = false
        updatePattern()
        queue.asyncAfter(deadline: .now() + .milliseconds(request.milliseconds)) {
            self.activeFormatIndex = request.reappearsHeld.formatIndex
            do { try self.provider?.addDevice(self.device) } catch { Self.fail("adding the device back", error) }
        }
    }

    func startSource() { queue.async { self.sourceRunning = true; self.updatePattern() } }
    func stopSource() { queue.async { self.sourceRunning = false; self.updatePattern() } }

    func startSink() {
        queue.async {
            self.sinkRunning = true
            self.target?.setFed(true)
            self.consume()
        }
    }

    func stopSink() {
        queue.async {
            self.sinkRunning = false
            self.sinkClient = nil
            self.target?.setFed(false)
        }
    }

    /// While the feed runs, the camera sends only what it relays.
    func setFed(_ fed: Bool) { queue.async { self.fed = fed; self.updatePattern() } }

    /// Sends a frame the feed received, while the camera's output stream runs.
    func relay(_ buffer: CMSampleBuffer, discontinuity: CMIOExtensionStream.DiscontinuityFlags) {
        nonisolated(unsafe) let buffer = buffer
        queue.async {
            guard self.sourceRunning else { return }
            self.source.stream.send(buffer, discontinuity: discontinuity, hostTimeInNanoseconds: nanoseconds(CMSampleBufferGetPresentationTimeStamp(buffer)))
        }
    }

    /// Relays every frame the driver wrote, as long as its input stream runs; polls while none is waiting.
    private func consume() {
        guard sinkRunning, let sink, let client = sinkClient else { return }
        sink.stream.consumeSampleBuffer(from: client) { received, sequence, discontinuity, _, _ in
            nonisolated(unsafe) let buffer = received
            self.queue.async {
                guard let buffer else {
                    self.queue.asyncAfter(deadline: .now() + .milliseconds(2)) { self.consume() }
                    return
                }
                let now = nanoseconds(CMClockGetTime(CMClockGetHostTimeClock()))
                sink.stream.notifyScheduledOutputChanged(CMIOExtensionScheduledOutput(sequenceNumber: sequence, hostTimeInNanoseconds: now))
                self.target?.relay(buffer, discontinuity: discontinuity)
                self.consume()
            }
        }
    }

    /// The own pattern runs while the output stream runs and nothing feeds the camera.
    private func updatePattern() {
        let wanted = sourceRunning && !fed
        if wanted, patternTimer == nil {
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: .nanoseconds(Int(1_000_000_000 / TestCameraProtocol.framesPerSecond)),
                           leeway: .milliseconds(1))
            timer.setEventHandler { self.sendPattern() }
            timer.resume()
            patternTimer = timer
        } else if !wanted, let timer = patternTimer {
            timer.cancel()
            patternTimer = nil
        }
    }

    /// Grey with a white bar that moves across, so every frame differs.
    private func sendPattern() {
        let index = activeFormatIndex
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pools[index], &buffer) == kCVReturnSuccess, let buffer else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.assumingMemoryBound(to: UInt8.self)
        let lumaRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let bar = (patternFrame * 8) % max(width - 32, 1)
        for y in 0..<height {
            let row = luma + y * lumaRow
            memset(row, 80, width)
            memset(row + bar, 235, 32)
        }
        memset(CVPixelBufferGetBaseAddressOfPlane(buffer, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(buffer, 1) * CVPixelBufferGetHeightOfPlane(buffer, 1))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        patternFrame += 1
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        var timing = CMSampleTimingInfo(duration: frameDuration, presentationTimeStamp: now, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateForImageBuffer(allocator: nil, imageBuffer: buffer, dataReady: true, makeDataReadyCallback: nil, refcon: nil,
                                           formatDescription: descriptions[index], sampleTiming: &timing, sampleBufferOut: &sample)
        guard let sample else { return }
        source.stream.send(sample, discontinuity: [], hostTimeInNanoseconds: nanoseconds(now))
    }
}

final class ProviderSource: NSObject, CMIOExtensionProviderSource, @unchecked Sendable {
    var provider: CMIOExtensionProvider!
    var devices: [DeviceSource] = []

    override init() {
        super.init()
        provider = CMIOExtensionProvider(source: self, clientQueue: nil)
        do {
            let camera = try DeviceSource(TestCameraProtocol.camera, provider: provider)
            devices = [camera, try DeviceSource(TestCameraProtocol.virtualCamera, provider: provider),
                       try DeviceSource(TestCameraProtocol.feed, provider: provider, feeding: camera)]
            for device in devices { try provider.addDevice(device.device) }
        } catch {
            fatalError("the test camera's devices cannot be made: \(error)")
        }
    }

    func connect(to client: CMIOExtensionClient) throws {}
    func disconnect(from client: CMIOExtensionClient) {}
    var availableProperties: Set<CMIOExtensionProperty> { [.providerManufacturer] }

    func providerProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionProviderProperties {
        let answer = CMIOExtensionProviderProperties(dictionary: [:])
        if properties.contains(.providerManufacturer) { answer.manufacturer = TestCameraProtocol.manufacturer }
        return answer
    }

    func setProviderProperties(_ providerProperties: CMIOExtensionProviderProperties) throws {}
}

let providerSource = ProviderSource()
CMIOExtensionProvider.startService(provider: providerSource.provider)
CFRunLoopRun()
