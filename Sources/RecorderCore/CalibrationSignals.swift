import AppKit
import AVFoundation
import CoreAudio
import QuartzCore
import RecorderLogic

/// A calibration run's signals (D94): a black window on every screen with
/// the instruction, white flashes on all of them, each with a click on the
/// default output aimed at the moment the flash is shown. The times are on
/// the host clock, in nanoseconds.
@MainActor
public final class CalibrationSignals {
    public struct Times: Sendable {
        /// When each flash was shown, the screens' average.
        public var flashes: [UInt64]
        /// When each click was aimed to come out of the speaker; empty when the output's delay is unknown.
        public var clicks: [UInt64]
    }

    /// About one flash a second, never more than 3 (photosensitivity), apart by more than the longest delay looked for.
    public static let flashCount = 10
    static let flashLength = 0.1
    /// The click played with each flash, a short tone: its length in seconds, its level well below full scale, its
    /// pitch, and its ramps in and out in seconds.
    static let clickLength = 0.06
    static let clickLevel: Float = 0.3
    static let clickPitch: Float = 1_000
    static let clickRampIn: Float = 0.001
    static let clickRampOut: Float = 0.01
    static let clickSampleRate = 48_000.0
    static let spacing = 1.2...1.6

    /// Whether the default output's delay can be known: a built-in or wired output, not Bluetooth, AirPlay, a virtual or
    /// aggregate device, or one whose transport cannot be read.
    public static var outputIsWired: Bool {
        guard let device = defaultOutputDevice() else { return false }
        return [.builtIn, .usb, .fireWire, .pci, .thunderbolt, .hdmi, .displayPort]
            .contains(deviceTransport(coreAudioValue: audioDeviceTransportType(device)))
    }

    /// Whether the screen is locked: no window shows over the lock screen, so no camera sees a flash.
    public static var screenIsLocked: Bool {
        ((CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }

    private var windows: [NSWindow] = []
    private var links: [CADisplayLink] = []
    private var targets: [Double] = []
    private var shown: [Double: [Double]] = [:]
    /// Per screen's display link: the next flash it shows, and until when it is white.
    private var nextFlash: [ObjectIdentifier: Int] = [:]
    private var whiteUntil: [ObjectIdentifier: Double] = [:]
    private var clicked: Set<Double> = []
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let click: AVAudioPCMBuffer
    private let clicks: Bool
    private var finished: CheckedContinuation<Void, Never>?

    /// `message` is shown on every screen; clicks only when `withClicks` and the output is wired.
    public init(message: String, withClicks: Bool) throws {
        clicks = withClicks && Self.outputIsWired
        let format = AVAudioFormat(standardFormatWithSampleRate: Self.clickSampleRate, channels: 1)!
        let rate = Float(Self.clickSampleRate)
        let length = Int(Self.clickLength * Self.clickSampleRate)
        click = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length))!
        click.frameLength = AVAudioFrameCount(length)
        // A tone with a clear onset, ramped in and out so the speaker does not crackle as a noise burst did.
        for index in 0..<length {
            let envelope = min(1, Float(index) / (Self.clickRampIn * rate), Float(length - index) / (Self.clickRampOut * rate))
            click.floatChannelData![0][index] = Self.clickLevel * envelope * sinf(Float(index) * 2 * .pi * Self.clickPitch / rate)
        }
        if clicks {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            try engine.start()
            player.play()
        }
        for screen in NSScreen.screens {
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false, screen: screen)
            window.level = .screenSaver
            window.backgroundColor = .black
            window.isReleasedWhenClosed = false
            let label = NSTextField(labelWithString: message)
            label.font = .systemFont(ofSize: 36, weight: .medium)
            label.textColor = .gray
            label.alignment = .center
            label.frame = NSRect(x: 0, y: screen.frame.height / 2 - 60, width: screen.frame.width, height: 120)
            window.contentView?.addSubview(label)
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    /// Flashes `flashCount` times, starting in `lead` seconds, then closes the windows.
    public func run(lead: Double = 1) async -> Times {
        var time = CACurrentMediaTime() + lead
        for _ in 0..<Self.flashCount {
            targets.append(time)
            time += Double.random(in: Self.spacing)
        }
        let aimed = targets
        // A screen asleep calls its display link no more: the run ends by the clock then.
        let limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(time - CACurrentMediaTime() + 2))
            self?.finish()
        }
        await withCheckedContinuation { continuation in
            finished = continuation
            for screen in NSScreen.screens.prefix(windows.count) {
                let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
                link.add(to: .main, forMode: .common)
                links.append(link)
            }
        }
        limit.cancel()
        links.forEach { $0.invalidate() }
        engine.stop()
        windows.forEach { $0.close() }
        return Times(
            flashes: aimed.compactMap { target in
                shown[target].map { UInt64($0.reduce(0, +) / Double($0.count) * 1_000_000_000) }
            },
            clicks: clicks ? aimed.map { UInt64($0 * 1_000_000_000) } : [])
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let index = links.firstIndex(where: { $0 === link }) else { return }
        let at = link.targetTimestamp
        let key = ObjectIdentifier(link)
        if clicks, let next = targets.first(where: { !clicked.contains($0) }), next - at < 0.3 {
            clicked.insert(next)
            let latency = engine.outputNode.presentationLatency
            player.scheduleBuffer(click, at: AVAudioTime(hostTime: hostTicks(seconds: next - latency)))
        }
        let flash = nextFlash[key, default: 0]
        if flash < targets.count, at >= targets[flash] - link.duration / 2 {
            shown[targets[flash], default: []].append(at)
            whiteUntil[key] = at + Self.flashLength
            nextFlash[key] = flash + 1
        }
        windows[index].backgroundColor = at < (whiteUntil[key] ?? 0) ? .white : .black
        if let last = targets.last, at > last + 1 { finish() }
    }

    private func finish() {
        finished?.resume()
        finished = nil
    }
}

private func hostTicks(seconds: Double) -> UInt64 {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    return UInt64(seconds * 1_000_000_000 * Double(info.denom) / Double(info.numer))
}

private func defaultOutputDevice() -> AudioObjectID? {
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    var device = AudioObjectID(0)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
    return status == noErr && device != 0 ? device : nil
}
