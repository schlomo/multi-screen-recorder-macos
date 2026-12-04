import AppKit
import Metal
import QuartzCore
import ArgumentParser
import CoreAudio
import EndToEndLogic
import Foundation

/// The flash helper, a process of its own while `calibration` records on full calibration: plays the test tone's
/// clicks on the default output and flashes the main screen white for `EndToEndValues.flashLength` from every
/// `EndToEndValues.flashPeriod`-th click on, by the tone's own time stamps, so the screen and the test camera show
/// the same flashes, the system audio and the audio relay's loopback device carry the same clicks, and a flash and its
/// click start together (lip sync). Another process than the driver's, as the audio relay leaves the driver's
/// own sound out. It ends with SIGTERM.
struct FlashHelper: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "flash",
        abstract: "The flash helper: flashes the main screen and plays the test tone on the default output until ended.")

    func run() throws {
        guard let output = CoreAudioDevices.defaultDevice(input: false).flatMap(CoreAudioDevices.uid) else {
            throw DriverError("there is no default output device for the clicks")
        }
        let tone = try TonePlayer(deviceUID: output)
        try tone.start()
        try MainActor.assumeIsolated {
            let flashes = try Flashes(firstSample: tone.firstSample)
            print("flashing")
            fflush(stdout)
            withExtendedLifetime((tone, flashes)) { NSApplication.shared.run() }
        }
    }
}

/// The flash window, drawn through a Metal layer so macOS tells when each flash's first frame went out
/// (`MTLDrawable.presentedTime`); each is printed as `flash <seconds>`, the tone's start as `tone <seconds>`, both host
/// time (`FlashHelperOutput`).
@MainActor
private final class Flashes {
    private let window: NSWindow
    private let layer = CAMetalLayer()
    private let queue: MTLCommandQueue
    private var timer: Timer?
    private var white: Bool?
    private var toneTold = false

    init(firstSample: FirstSample) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw DriverError("no Metal device for the flash window")
        }
        self.queue = queue
        NSApplication.shared.setActivationPolicy(.accessory)
        let frame = NSScreen.screens.first?.frame ?? .zero
        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.level = .screenSaver
        layer.device = device
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = true
        let view = NSView(frame: frame)
        view.wantsLayer = true
        view.layer = layer
        layer.drawableSize = CGSize(width: frame.width * window.backingScaleFactor, height: frame.height * window.backingScaleFactor)
        window.contentView = view
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        draw(white: false)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(firstSample.hostTime) }
        }
    }

    private func tick(_ toneStart: Double?) {
        guard let toneStart else { return }
        if !toneTold {
            toneTold = true
            Self.tell("tone \(toneStart)")
        }
        let now = Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime())) / 1e9
        let phase = (now - toneStart).truncatingRemainder(dividingBy: EndToEndValues.flashPeriod)
        let white = phase >= 0 && phase < EndToEndValues.flashLength
        if white != self.white { draw(white: white) }
    }

    private func draw(white: Bool) {
        self.white = white
        guard let drawable = layer.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = white ? MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1) : MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        // presentedTime is 0 when the frame never went out.
        if white { drawable.addPresentedHandler { Self.tell($0.presentedTime > 0 ? "flash \($0.presentedTime)" : "flash-not-presented") } }
        buffer.present(drawable)
        buffer.commit()
    }

    nonisolated private static func tell(_ line: String) {
        print(line)
        fflush(stdout)
    }
}
