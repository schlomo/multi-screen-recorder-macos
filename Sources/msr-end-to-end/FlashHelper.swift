import AppKit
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
        MainActor.assumeIsolated {
            let flashes = Flashes(firstSample: tone.firstSample)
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

    init(firstSample: FirstSample) {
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
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                let now = Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime())) / 1e9
                let phase = firstSample.hostTime.map { (now - $0).truncatingRemainder(dividingBy: EndToEndValues.flashPeriod) }
                let color: NSColor = phase.map { $0 >= 0 && $0 < EndToEndValues.flashLength } == true ? .white : .black
                if self?.window.backgroundColor != color { self?.window.backgroundColor = color }
            }
        }
    }
}
