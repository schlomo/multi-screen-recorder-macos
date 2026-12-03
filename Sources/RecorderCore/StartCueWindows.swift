import AppKit
import QuartzCore
import RecorderLogic

/// Shows the start cues (`StartCues`) on the screens: a click-through
/// window per screen that takes no focus, above normal windows and on all
/// Spaces. The screen capture excludes no window, so the green dot is in
/// the screen files.
@MainActor
public final class StartCueWindows {
    private var cues: StartCues
    private var windows: [UInt32: (cue: StartCues.Cue, window: NSWindow)] = [:]
    private var greenDotEnd: Task<Void, Never>?

    /// At Start, `recorded` the display IDs of the screens the recording records.
    public init(recorded: Set<UInt32>) {
        cues = StartCues(recorded: recorded)
        show()
    }

    /// `recorded` the display IDs of the screens recorded at the common start.
    public func commonStartPassed(recorded: Set<UInt32>) {
        cues.commonStartPassed(recorded: recorded, at: CACurrentMediaTime())
        show()
        greenDotEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(StartCues.greenDotLength - StartCues.greenDotFadeOut))
            // The dot's end is the end of the cues, whatever the clock says: its fade-out starts now and ends with its length.
            guard let self, !Task.isCancelled else { return }
            cues.stopped()
            show()
        }
    }

    public func close() {
        greenDotEnd?.cancel()
        cues.stopped()
        show()
    }

    /// Each screen's window as its cue is at `now`.
    private func show(at now: Double = CACurrentMediaTime()) {
        var shown: [UInt32: (cue: StartCues.Cue, window: NSWindow)] = [:]
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            let id = number.uint32Value
            let current = windows.removeValue(forKey: id)
            guard let cue = cues.cue(on: id, at: now) else {
                current.map { fadeOut($0.window, cue: $0.cue) }
                continue
            }
            if let current, current.cue == cue {
                shown[id] = current
                continue
            }
            current.map { $0.window.close() }
            shown[id] = (cue, window(cue, on: screen))
        }
        // A screen gone since is gone with its window.
        for (_, gone) in windows { gone.window.close() }
        windows = shown
    }

    private func fadeOut(_ window: NSWindow, cue: StartCues.Cue) {
        guard cue == .greenDot else { return window.close() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = StartCues.greenDotFadeOut
            window.animator().alphaValue = 0
        }
        Task {
            try? await Task.sleep(for: .seconds(StartCues.greenDotFadeOut))
            window.close()
        }
    }

    private func window(_ cue: StartCues.Cue, on screen: NSScreen) -> NSWindow {
        let content: NSView = switch cue {
        case .startingSign: startingSign()
        case .greenDot: greenDot()
        }
        let size = content.fittingSize
        let frame = NSRect(
            x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2, width: size.width, height: size.height)
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.contentView = content
        window.setFrame(frame, display: true)
        if cue == .greenDot {
            window.alphaValue = 0
            window.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = StartCues.greenDotFadeIn
                window.animator().alphaValue = 1
            }
        } else {
            window.orderFrontRegardless()
        }
        return window
    }

    private func startingSign() -> NSView {
        let label = NSTextField(labelWithString: StartCues.startingSignText)
        label.font = .systemFont(ofSize: StartCues.startingSignFontSize, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = StartCues.startingSignCornerRadius
        background.layer?.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(label)
        let padding = StartCues.startingSignPadding
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: padding.horizontal),
            label.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -padding.horizontal),
            label.topAnchor.constraint(equalTo: background.topAnchor, constant: padding.vertical),
            label.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -padding.vertical),
        ])
        return withShadow(background)
    }

    private func greenDot() -> NSView {
        let diameter = StartCues.greenDotDiameter
        let dot = NSView(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = diameter / 2
        dot.layer?.backgroundColor = cgColour(StartCues.greenDotColour)
        dot.layer?.borderWidth = StartCues.greenDotRingWidth
        dot.layer?.borderColor = cgColour(StartCues.greenDotRingColour)
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: diameter), dot.heightAnchor.constraint(equalToConstant: diameter),
        ])
        return withShadow(dot)
    }

    /// `view` inside a margin its soft shadow falls into.
    private func withShadow(_ view: NSView) -> NSView {
        let margin = StartCues.shadowRadius * 2
        let container = NSView()
        container.wantsLayer = true
        container.layer?.shadowColor = NSColor.black.cgColor
        container.layer?.shadowOpacity = Float(StartCues.shadowOpacity)
        container.layer?.shadowRadius = StartCues.shadowRadius
        container.layer?.shadowOffset = .zero
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: margin),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -margin),
            view.topAnchor.constraint(equalTo: container.topAnchor, constant: margin),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -margin),
        ])
        return container
    }

    private func cgColour(_ colour: StartCues.Colour) -> CGColor {
        CGColor(srgbRed: colour.red, green: colour.green, blue: colour.blue, alpha: colour.alpha)
    }
}
