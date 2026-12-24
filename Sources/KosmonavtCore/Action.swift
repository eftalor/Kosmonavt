/// A keyboard action. Raw values are the names used in the config (`shortcuts.<action>`).
public enum Action: String, CaseIterable, Sendable {
    case moveLeft, moveRight, moveToScreen1, moveToScreen2, moveToScreen3, swapUp, swapDown, flipSplit
    case toggleFloat, toggleZoom, evenSplits, toggleScreenMode, toggleBorder, pauseAll, showShortcuts

    /// The spec's default keys, from `defaultText`.
    public static let defaults: [Action: KeyCombo] = defaultText.compactMapValues(KeyCombo.parse)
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

/// A key and its modifiers, in Carbon values: key codes are physical keys (kVK_*), modifiers are
/// controlKey 4096, optionKey 2048, shiftKey 512, cmdKey 256.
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
