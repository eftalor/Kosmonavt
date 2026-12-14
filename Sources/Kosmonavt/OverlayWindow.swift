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

    func hide() {
        guard shown != nil else { return }
        panel.orderOut(nil)
        shown = nil
    }
}
