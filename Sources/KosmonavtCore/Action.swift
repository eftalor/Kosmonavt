/// A keyboard action. Raw values are the names used in the config (`shortcuts.<action>`).
public enum Action: String, CaseIterable, Sendable {
    case moveLeft, moveRight, moveToScreen1, moveToScreen2, moveToScreen3, swapUp, swapDown
    case toggleScreenMode, pauseAll, toggleBorder, toggleFloat, evenSplits, toggleZoom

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
        ]
    }()
}

/// A key and its modifiers, in Carbon values.
public struct KeyCombo: Sendable, Hashable {
    public let keyCode: UInt32
    public let modifiers: UInt32
    public init(keyCode: UInt32, modifiers: UInt32) { self.keyCode = keyCode; self.modifiers = modifiers }
}
