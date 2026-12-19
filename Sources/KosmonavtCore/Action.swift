/// A keyboard action. Raw values are the names used in the config (`shortcuts.<action>`).
public enum Action: String, CaseIterable, Sendable {
    case moveLeft, moveRight, moveToScreen1, moveToScreen2, moveToScreen3, swapUp, swapDown, flipSplit
    case toggleFloat, toggleZoom, evenSplits, toggleScreenMode, toggleBorder, pauseAll, showShortcuts

    /// The spec's default keys. Carbon values: key codes are physical keys (kVK_*), modifiers are
    /// controlKey 4096, optionKey 2048, shiftKey 512, cmdKey 256.
    public static let defaults: [Action: KeyCombo] = {
        let ctrlOpt: UInt32 = 4096 | 2048
        func k(_ code: UInt32, _ mods: UInt32 = ctrlOpt) -> KeyCombo { KeyCombo(keyCode: code, modifiers: mods) }
        return [
            .moveLeft: k(123), .moveRight: k(124),                          // ⌃⌥← ⌃⌥→
            .moveToScreen1: k(18), .moveToScreen2: k(19), .moveToScreen3: k(20),   // ⌃⌥1 2 3
            .swapUp: k(126), .swapDown: k(125),                             // ⌃⌥↑ ⌃⌥↓
            .toggleScreenMode: k(17), .pauseAll: k(17, ctrlOpt | 512),      // ⌃⌥T ⌃⌥⇧T
            .toggleBorder: k(11), .toggleFloat: k(3), .evenSplits: k(24),   // ⌃⌥B ⌃⌥F ⌃⌥=
            .toggleZoom: k(36),                                             // ⌃⌥Return
            .flipSplit: k(15), .showShortcuts: k(4),                        // ⌃⌥R ⌃⌥H
        ]
    }()
}

extension Action {
    /// What the action does, for the shortcuts cheat sheet.
    public var title: String {
        switch self {
        case .moveLeft: "Move the window to the screen on the left"
        case .moveRight: "Move the window to the screen on the right"
        case .moveToScreen1: "Move the window to screen 1 (screens count from the left)"
        case .moveToScreen2: "Move the window to screen 2"
        case .moveToScreen3: "Move the window to screen 3"
        case .swapUp: "Swap the window with the one above"
        case .swapDown: "Swap the window with the one below"
        case .flipSplit: "Flip the window's split: side by side ↔ one above the other"
        case .toggleFloat: "Float the window, or tile it again"
        case .toggleZoom: "Zoom: the window fills its screen, or goes back to its tile"
        case .evenSplits: "Even out the splits on this screen"
        case .toggleScreenMode: "Tile or Free: this screen tiles, or is left alone"
        case .toggleBorder: "Focus border on or off"
        case .pauseAll: "Pause or resume Kosmonavt"
        case .showShortcuts: "Show or hide this list"
        }
    }
}

/// A key and its modifiers, in Carbon values.
public struct KeyCombo: Sendable, Hashable {
    public let keyCode: UInt32
    public let modifiers: UInt32
    public init(keyCode: UInt32, modifiers: UInt32) { self.keyCode = keyCode; self.modifiers = modifiers }

    /// As macOS menus write it: "⌃⌥⇧T", "⌃⌥←", "⌃⌥Return".
    public var symbols: String {
        var out = ""
        if modifiers & 4096 != 0 { out += "⌃" }
        if modifiers & 2048 != 0 { out += "⌥" }
        if modifiers & 512 != 0 { out += "⇧" }
        if modifiers & 256 != 0 { out += "⌘" }
        return out + (Self.keySymbols[keyCode] ?? "key \(keyCode)")
    }

    private static let keySymbols: [UInt32: String] = {
        var k: [UInt32: String] = [123: "←", 124: "→", 125: "↓", 126: "↑", 24: "=", 27: "-", 49: "Space",
                                   36: "Return", 48: "Tab", 53: "Esc"]
        let letters = "ASDFHGZXCV_BQWERYT"
        for (i, c) in letters.enumerated() where c != "_" { k[UInt32(i)] = String(c) }
        for (c, code) in [("O", 31), ("U", 32), ("I", 34), ("P", 35), ("L", 37), ("J", 38), ("K", 40), ("N", 45), ("M", 46),
                          ("1", 18), ("2", 19), ("3", 20), ("4", 21), ("5", 23), ("6", 22), ("7", 26), ("8", 28),
                          ("9", 25), ("0", 29)] as [(String, UInt32)] { k[code] = c }
        return k
    }()
}
