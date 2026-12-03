import AppKit
import ArgumentParser
import CoreAudio
import EndToEndLogic
import Foundation

/// The flash helper, a process of its own while `calibration` records on full calibration: flashes the main screen
/// white, `EndToEndValues.flashLength` every `EndToEndValues.flashPeriod`, and plays the test tone's clicks on the
/// default output, so the screen and the test camera show the same flashes and the system audio and the audio relay's
/// loopback device carry the same clicks. Another process than the driver's, as the audio relay leaves the driver's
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
        MainActor.assumeIsolated {
            let flashes = Flashes()
            print("flashing")
            fflush(stdout)
            withExtendedLifetime((tone, flashes)) { NSApplication.shared.run() }
        }
    }
}

@MainActor
private final class Flashes {
    private let window: NSWindow
    private var timer: Timer?

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let frame = NSScreen.screens.first?.frame ?? .zero
        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.level = .screenSaver
        window.backgroundColor = .black
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        let started = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                let phase = Date().timeIntervalSince(started).truncatingRemainder(dividingBy: EndToEndValues.flashPeriod)
                let color: NSColor = phase < EndToEndValues.flashLength ? .white : .black
                if self?.window.backgroundColor != color { self?.window.backgroundColor = color }
            }
        }
    }
}
