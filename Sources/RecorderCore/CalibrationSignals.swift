import AppKit
import AVFoundation
import CoreAudio
import QuartzCore
import RecorderLogic

/// A calibration run's signals (D94): a black window on every screen with
/// a countdown to the run's end and the instruction below it, white flashes on all of them, each with a calibration tone on the
/// default output aimed at the moment the flash is shown. The times are on
/// the host clock, in nanoseconds.
@MainActor
public final class CalibrationSignals {
    public struct Times: Sendable {
        /// When each flash was shown, the screens' average.
        public var flashes: [UInt64]
        /// When each calibration tone was aimed to come out of the speaker; empty when the output's delay is unknown.
        public var tones: [UInt64]

        public init(flashes: [UInt64], tones: [UInt64]) {
            self.flashes = flashes
            self.tones = tones
        }
    }

    /// About one flash a second, never more than 3 (photosensitivity), apart by more than the longest delay looked for.
    public static let flashCount = 10
    static let flashLength = 0.1
    static let toneSampleRate = 48_000.0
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
    private var countdowns: [NSTextField] = []
    /// When the run ends, on the host clock in seconds.
    private var end = 0.0
    private var links: [CADisplayLink] = []
    private var targets: [Double] = []
    private var shown: [Double: [Double]] = [:]
    /// Per screen's display link: the next flash it shows, and until when it is white.
    private var nextFlash: [ObjectIdentifier: Int] = [:]
    private var whiteUntil: [ObjectIdentifier: Double] = [:]
    private var played: Set<Double> = []
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let tone: AVAudioPCMBuffer
    private let playsTones: Bool
    private var finished: CheckedContinuation<Void, Never>?

    /// `message` is shown on every screen; calibration tones play only when the output is wired.
    public init(message: String) throws {
        playsTones = Self.outputIsWired
        let format = AVAudioFormat(standardFormatWithSampleRate: Self.toneSampleRate, channels: 1)!
        let samples = CalibrationAnalysis.tone(sampleRate: Self.toneSampleRate)
        tone = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        tone.frameLength = AVAudioFrameCount(samples.count)
        for (index, sample) in samples.enumerated() { tone.floatChannelData![0][index] = sample }
        if playsTones {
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
            let countdown = NSTextField(labelWithString: "")
            countdown.font = .monospacedDigitSystemFont(ofSize: 160, weight: .semibold)
            countdown.textColor = .gray
            countdown.alignment = .center
            countdown.frame = NSRect(x: 0, y: screen.frame.height / 2 - 20, width: screen.frame.width, height: 200)
            let label = NSTextField(wrappingLabelWithString: message)
            label.font = .systemFont(ofSize: 36, weight: .medium)
            label.textColor = .gray
            label.alignment = .center
            label.frame = NSRect(x: 0, y: screen.frame.height / 2 - 140, width: screen.frame.width, height: 120)
            window.contentView?.addSubview(countdown)
            window.contentView?.addSubview(label)
            countdowns.append(countdown)
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    /// Flashes `flashCount` times, starting in `lead` seconds, then closes the windows; cancelled, it ends at once, with
    /// the flashes shown so far.
    public func run(lead: Double) async -> Times {
        var time = CACurrentMediaTime() + lead
        for _ in 0..<Self.flashCount {
            targets.append(time)
            time += Double.random(in: Self.spacing)
        }
        let aimed = targets
        end = (targets.last ?? time) + 1
        showCountdown(at: CACurrentMediaTime())
        // A screen asleep calls its display link no more: the run ends by the clock then.
        let limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(time - CACurrentMediaTime() + 2))
            self?.finish()
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                finished = continuation
                guard !Task.isCancelled else { return finish() }
                for screen in NSScreen.screens.prefix(windows.count) {
                    let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
                    link.add(to: .main, forMode: .common)
                    links.append(link)
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish() }
        }
        limit.cancel()
        links.forEach { $0.invalidate() }
        windows.forEach { $0.close() }
        CATransaction.flush()
        engine.stop()
        return Times(
            flashes: aimed.compactMap { target in
                shown[target].map { UInt64($0.reduce(0, +) / Double($0.count) * 1_000_000_000) }
            },
            tones: playsTones ? aimed.map { UInt64($0 * 1_000_000_000) } : [])
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let index = links.firstIndex(where: { $0 === link }) else { return }
        let at = link.targetTimestamp
        let key = ObjectIdentifier(link)
        if playsTones, let next = targets.first(where: { !played.contains($0) }), next - at < 0.3 {
            played.insert(next)
            let latency = engine.outputNode.presentationLatency
            player.scheduleBuffer(tone, at: AVAudioTime(hostTime: hostTicks(seconds: next - latency)))
        }
        let flash = nextFlash[key, default: 0]
        if flash < targets.count, at >= targets[flash] - link.duration / 2 {
            shown[targets[flash], default: []].append(at)
            whiteUntil[key] = at + Self.flashLength
            nextFlash[key] = flash + 1
        }
        windows[index].backgroundColor = at < (whiteUntil[key] ?? 0) ? .white : .black
        showCountdown(at: at)
        if at > end { finish() }
    }

    /// The whole seconds left until the run ends, on every screen.
    private func showCountdown(at time: Double) {
        let text = "\(max(0, Int((end - time).rounded(.up))))"
        for countdown in countdowns where countdown.stringValue != text { countdown.stringValue = text }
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
