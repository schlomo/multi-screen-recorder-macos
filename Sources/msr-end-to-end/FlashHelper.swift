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

/// The flash window, drawn on the screen's display link through a Metal layer, so macOS tells when each flash's first
/// frame went out: its presented time (`MTLDrawable.presentedTime`), or where that is 0 (the VM, 2026-12-04) the
/// display link's target time for the frame, which is when macOS means it to go out, not a record that it did. Each
/// is printed as `flash <seconds> presented|display-link`, the tone's start as `tone <seconds>`, both host time
/// (`FlashHelperOutput`).
@MainActor
private final class Flashes: NSObject {
    private let window: NSWindow
    private let layer = CAMetalLayer()
    private let queue: MTLCommandQueue
    private let firstSample: FirstSample
    private var link: CADisplayLink?
    private var white: Bool?
    private var toneTold = false

    init(firstSample: FirstSample) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw DriverError("no Metal device for the flash window")
        }
        guard let frame = NSScreen.screens.first?.frame else { throw DriverError("no screen for the flash window") }
        self.queue = queue
        self.firstSample = firstSample
        NSApplication.shared.setActivationPolicy(.accessory)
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
        super.init()
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        draw(white: false, target: 0)
        let link = view.displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Each frame of the screen: white when the time it is meant to go out falls in a flash, which starts at a click.
    @objc private func step(_ link: CADisplayLink) {
        guard let toneStart = firstSample.hostTime else { return }
        if !toneTold {
            toneTold = true
            Self.tell("tone \(toneStart)")
        }
        // targetTimestamp is host time in seconds (mach_absolute_time), as the tone's time stamps are.
        let phase = (link.targetTimestamp - toneStart).truncatingRemainder(dividingBy: EndToEndValues.flashPeriod)
        let white = phase >= 0 && phase < EndToEndValues.flashLength
        if white != self.white { draw(white: white, target: link.targetTimestamp) }
    }

    private func draw(white: Bool, target: Double) {
        self.white = white
        guard let drawable = layer.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = white ? MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1) : MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        // presentedTime is 0 when the frame never went out.
        if white {
            drawable.addPresentedHandler { Self.tell($0.presentedTime > 0 ? "flash \($0.presentedTime) presented" : "flash \(target) display-link") }
        }
        buffer.present(drawable)
        buffer.commit()
    }

    nonisolated private static func tell(_ line: String) {
        print(line)
        fflush(stdout)
    }
}
