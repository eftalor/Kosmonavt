import AppKit

/// A click-through translucent panel above normal windows on every Space: the drop preview (later, the border).
@MainActor
final class OverlayWindow {
    private let panel: NSPanel
    private var shown: NSRect?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
        v.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.7).cgColor
        v.layer?.borderWidth = 2
        v.layer?.cornerRadius = 12
        panel.contentView = v
    }

    /// Shows the panel at `ax` (Accessibility coordinates: top-left origin), sliding there in 0.12 s if it's up.
    func show(frame ax: CGRect) {
        let h = NSScreen.screens.first?.frame.height ?? 0
        let r = NSRect(x: ax.minX, y: h - ax.maxY, width: ax.width, height: ax.height)
        guard r != shown else { return }
        if shown == nil {
            panel.setFrame(r, display: true)
            panel.orderFrontRegardless()
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().setFrame(r, display: true)
            }
        }
        shown = r
    }

    private static var current: NSPanel?

    /// A short label ("Tile" / "Free") in the middle of a screen (`screenAX` in Accessibility coordinates), 0.8 s.
    static func flash(_ text: String, on screenAX: CGRect) {
        current?.orderOut(nil)   // a quick second press replaces the label instead of stacking on it
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 28, weight: .semibold)
        label.textColor = .white
        label.sizeToFit()
        let size = CGSize(width: label.frame.width + 48, height: label.frame.height + 24)
        let h = NSScreen.screens.first?.frame.height ?? 0
        let r = NSRect(x: screenAX.midX - size.width / 2, y: h - screenAX.midY - size.height / 2,
                       width: size.width, height: size.height)
        let panel = NSPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let box = NSView(frame: NSRect(origin: .zero, size: size))
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
        box.layer?.cornerRadius = 14
        label.frame.origin = CGPoint(x: 24, y: 12)
        box.addSubview(label)
        panel.contentView = box
        panel.orderFrontRegardless()
        current = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            MainActor.assumeIsolated {
                guard current === panel else { return }
                current = nil
                NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; panel.animator().alphaValue = 0 },
                                                     completionHandler: { MainActor.assumeIsolated { panel.orderOut(nil) } })
            }
        }
    }

    func hide() {
        guard shown != nil else { return }
        panel.orderOut(nil)
        shown = nil
    }
}
