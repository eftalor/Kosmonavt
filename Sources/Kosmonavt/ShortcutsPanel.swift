import AppKit
import KosmonavtCore

/// The cheat sheet (⌃⌥H, or the menu): every shortcut as it's bound now, config included. It takes the keyboard
/// without activating Kosmonavt, like Spotlight; Esc, ⌃⌥H, a click on it or a click elsewhere closes it.
@MainActor
enum ShortcutsPanel {
    private static var panel: KeyPanel?

    static func toggle(_ keys: [Action: KeyCombo]) {
        if panel != nil { hide() } else { show(keys) }
    }

    static func hide() {
        guard let p = panel else { return }
        panel = nil
        p.orderOut(nil)
    }

    static func show(_ keys: [Action: KeyCombo]) {
        hide()
        let grid = NSGridView(numberOfColumns: 2, rows: 0)
        grid.rowSpacing = 7
        grid.columnSpacing = 18
        for a in Action.allCases {
            let key = NSTextField(labelWithString: keys[a]?.symbols ?? "—")
            key.font = .monospacedSystemFont(ofSize: 14, weight: .semibold)
            key.textColor = .white
            let what = NSTextField(labelWithString: a.title)
            what.font = .systemFont(ofSize: 14)
            what.textColor = NSColor.white.withAlphaComponent(0.85)
            grid.addRow(with: [key, what])
        }
        grid.column(at: 0).xPlacement = .trailing

        let title = NSTextField(labelWithString: "Kosmonavt shortcuts")
        title.font = .systemFont(ofSize: 17, weight: .bold)
        title.textColor = .white
        let foot = NSTextField(wrappingLabelWithString:
            "Mouse: drag a window onto another to tile it there; drag an edge to resize. "
            + "Change keys in the config (menu › Open Config). Esc closes this.")
        foot.font = .systemFont(ofSize: 12)
        foot.textColor = NSColor.white.withAlphaComponent(0.6)
        let width = grid.fittingSize.width
        foot.preferredMaxLayoutWidth = width
        foot.widthAnchor.constraint(equalToConstant: width).isActive = true

        let stack = NSStackView(views: [title, grid, foot])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 26, bottom: 20, right: 26)
        let size = CGSize(width: width + 52, height: stack.fittingSize.height)

        let box = NSView(frame: NSRect(origin: .zero, size: size))
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
        box.layer?.cornerRadius = 16
        stack.frame = box.bounds
        box.addSubview(stack)
        box.addSubview(ClickCatcher(frame: box.bounds))

        // On the screen under the pointer (AppKit coordinates here, bottom-left origin).
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let vf = screen?.visibleFrame ?? .zero
        let r = NSRect(x: vf.midX - size.width / 2, y: vf.midY - size.height / 2, width: size.width, height: size.height)
        let p = KeyPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .popUpMenu
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.contentView = box
        panel = p
        p.makeKeyAndOrderFront(nil)
    }

    /// Borderless panels can't take the keyboard unless they say so.
    private final class KeyPanel: NSPanel {
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { ShortcutsPanel.hide() }
        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { ShortcutsPanel.hide() } else { super.keyDown(with: event) }
        }
        override func resignKey() {
            super.resignKey()
            if ShortcutsPanel.panel === self { ShortcutsPanel.hide() }
        }
    }

    private final class ClickCatcher: NSView {
        override func mouseDown(with event: NSEvent) { ShortcutsPanel.hide() }
    }
}
