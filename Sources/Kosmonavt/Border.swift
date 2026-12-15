import AppKit
import KosmonavtCore

/// The focus border: a click-through rounded outline just outside the focused window, solid on a tiled one and
/// dashed (by default) on a floating one, ordered right above it (so windows in front of it also cover its border).
/// Event-driven: it moves only when the window does.
@MainActor
final class Border {
    private let panel: NSPanel
    private let outline = CAShapeLayer()
    private var shownFor: CGWindowID?
    private var style = Config().border
    private var shownFrame: CGRect?
    private var shownDashed = false
    private var colorObserver: NSObjectProtocol?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.level = .normal
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        let v = NSView()
        let root = CALayer()
        v.layer = root          // a layer-hosting view: set the layer first, then wantsLayer
        v.wantsLayer = true
        outline.fillColor = nil
        root.addSublayer(outline)
        panel.contentView = v
        // "accent" follows a new accent colour picked in System Settings.
        colorObserver = NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification,
                                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { guard let self else { return }; self.apply(self.style) }
        }
    }

    func apply(_ s: BorderStyle) {
        style = s
        outline.strokeColor = Self.color(s.color).withAlphaComponent(min(max(s.opacity, 0), 1)).cgColor
        outline.lineWidth = min(max(s.width, 0.5), 12)
        setDash()
        if let id = shownFor, let f = Private.bounds(of: id) { place(around: f) }
    }

    /// Shows the border around window `id` whose frame is `ax` (Accessibility coordinates); fades in on a new window.
    func show(around ax: CGRect, window id: CGWindowID, dashed: Bool = false) {
        guard id != shownFor || ax != shownFrame || dashed != shownDashed else { return }   // nothing changed: no work
        shownFrame = ax
        if dashed != shownDashed { shownDashed = dashed; setDash() }
        place(around: ax)
        panel.order(.above, relativeTo: Int(id))
        if shownFor != id {
            panel.alphaValue = 0
            NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 1 }
        }
        shownFor = id
    }

    func hide() {
        guard shownFor != nil else { return }
        shownFor = nil
        shownFrame = nil
        panel.orderOut(nil)
    }

    var window: CGWindowID? { shownFor }

    /// Dashes 3 widths long with 2-width gaps (6 and 4 points at the default width), or a solid line.
    private func setDash() {
        let w = outline.lineWidth
        outline.lineDashPattern = shownDashed ? [NSNumber(value: Double(w * 3)), NSNumber(value: Double(w * 2))] : nil
    }

    private func place(around ax: CGRect) {
        let w = outline.lineWidth
        let h = NSScreen.screens.first?.frame.height ?? 0
        let outer = ax.insetBy(dx: -w, dy: -w)
        panel.setFrame(NSRect(x: outer.minX, y: h - outer.maxY, width: outer.width, height: outer.height), display: false)
        let local = CGRect(origin: .zero, size: outer.size).insetBy(dx: w / 2, dy: w / 2)
        let r = max(style.radius + w / 2, 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.frame = CGRect(origin: .zero, size: outer.size)
        outline.path = CGPath(roundedRect: local, cornerWidth: min(r, local.width / 2), cornerHeight: min(r, local.height / 2), transform: nil)
        CATransaction.commit()
    }

    /// "accent" → the system accent colour; "#RRGGBB" → that colour; anything else → accent.
    static func color(_ s: String) -> NSColor {
        let hex = s.hasPrefix("#") ? String(s.dropFirst()) : ""
        guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return .controlAccentColor }
        return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
