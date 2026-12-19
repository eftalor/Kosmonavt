import CoreGraphics
import Foundation

public enum ScreenMode: String, Sendable, Equatable { case tile, free }

/// How the focused floating window is outlined.
public enum FloatBorder: String, Sendable, Equatable { case dashed, solid, off }

public struct BorderStyle: Sendable, Equatable {
    public var enabled: Bool
    public var color: String      // "accent" or "#RRGGBB"
    public var width: CGFloat
    public var opacity: CGFloat
    public var radius: CGFloat
    public var float: FloatBorder
    public init(enabled: Bool, color: String, width: CGFloat, opacity: CGFloat, radius: CGFloat, float: FloatBorder = .dashed) {
        self.enabled = enabled; self.color = color; self.width = width; self.opacity = opacity; self.radius = radius
        self.float = float
    }
}

/// What the border looks like around a window.
public enum BorderLook: Sendable, Equatable { case none, solid, dashed }

extension BorderStyle {
    /// Float reasons that mean "a real window Kosmonavt chose not to tile" (the app's `floatReason` words).
    public static let floatsByChoice: Set<String> = ["not resizable", "floated by hand", "on the float list", "small"]

    /// The border a focused floating window gets: per `float`, only for windows floating by choice, never on a
    /// Free screen (Kosmonavt leaves those alone).
    public func forFloating(reason: String?, onFreeScreen: Bool) -> BorderLook {
        guard let reason, Self.floatsByChoice.contains(reason), !onFreeScreen else { return .none }
        switch float {
        case .dashed: return .dashed
        case .solid: return .solid
        case .off: return .none
        }
    }
}

public struct ConfigError: Error, Equatable, Sendable {
    public let line: Int
    public let message: String
    public init(line: Int, message: String) { self.line = line; self.message = message }
}

/// `~/.config/kosmonavt/config.toml` (spec › Config). Missing keys keep their defaults; unknown keys are listed in
/// `unknownKeys` for the app to log.
public struct Config: Sendable, Equatable {
    public var gap: CGFloat = 8
    public var border = BorderStyle(enabled: true, color: "accent", width: 2, opacity: 0.7, radius: 12)
    public var float: [String] = ["local.minideck", "com.apple.systempreferences", "com.apple.ActivityMonitor"]
    public var shortcuts: [String: String] = [:]      // config name → "ctrl+alt+left"; only those set in the file
    public var screens: [String: ScreenMode] = [:]    // display UUID → mode; written by the app
    public var unknownKeys: [String] = []
    public init() {}

    public static func parse(_ toml: String) throws(ConfigError) -> Config {
        var c = Config()
        for e in try TOMLLite.parse(toml) {
            func number() throws(ConfigError) -> CGFloat {
                guard case .number(let d) = e.value else { throw ConfigError(line: e.line, message: "\(e.path) needs a number") }
                return CGFloat(d)
            }
            // A finite value in lo...hi (NaN and infinity fail the comparison).
            func ranged(_ lo: Double, _ hi: Double, _ message: String) throws(ConfigError) -> Double {
                let v = try number()
                guard v >= lo, v <= hi else { throw ConfigError(line: e.line, message: message) }
                return v
            }
            func string() throws(ConfigError) -> String {
                guard case .string(let s) = e.value else { throw ConfigError(line: e.line, message: "\(e.path) needs \"text\"") }
                return s
            }
            switch e.path {
            case "gap":
                let g = try number()
                guard g >= 0, g <= 100 else { throw ConfigError(line: e.line, message: "gap is 0 to 100 points") }
                c.gap = g
            case "float":
                guard case .strings(let a) = e.value else { throw ConfigError(line: e.line, message: "float needs [\"bundle.id\", ...]") }
                c.float = a
            case "border.enabled":
                guard case .bool(let b) = e.value else { throw ConfigError(line: e.line, message: "border.enabled needs true or false") }
                c.border.enabled = b
            case "border.color": c.border.color = try string()
            case "border.width": c.border.width = try ranged(0.5, 12, "border width is 0.5 to 12 points")
            case "border.opacity": c.border.opacity = try ranged(0, 1, "border opacity is 0 to 1")
            case "border.radius": c.border.radius = try ranged(0, 40, "border radius is 0 to 40 points")
            case "border.float":
                guard let f = FloatBorder(rawValue: try string()) else {
                    throw ConfigError(line: e.line, message: "border float is \"dashed\", \"solid\" or \"off\"")
                }
                c.border.float = f
            default:
                if e.path.hasPrefix("shortcuts.") {
                    c.shortcuts[String(e.path.dropFirst("shortcuts.".count))] = try string()
                } else if e.path.hasPrefix("screens.") {
                    guard let mode = ScreenMode(rawValue: try string()) else {
                        throw ConfigError(line: e.line, message: "a screen is \"tile\" or \"free\"")
                    }
                    c.screens[String(e.path.dropFirst("screens.".count))] = mode
                } else {
                    c.unknownKeys.append(e.path)
                }
            }
        }
        return c
    }

    /// `state.toml` as the app writes it: the app owns that file and never writes config.toml.
    public static func stateText(screens: [String: ScreenMode], borderEnabled: Bool?) -> String {
        var lines = ["# Written by Kosmonavt: Tile or Free per screen (⌃⌥T or the menu) and the border on/off (⌃⌥B)."]
        if let b = borderEnabled { lines += ["[border]", "enabled = \(b)"] }
        lines.append("[screens]")
        lines += screens.keys.sorted().map { "\"\($0)\" = \"\(screens[$0]!.rawValue)\"" }
        return lines.joined(separator: "\n") + "\n"
    }

    /// `config` with what state.toml says: its screens, and the border on/off when it has one. Unreadable: unchanged.
    public static func applyingState(_ text: String, to config: Config) -> Config {
        guard let state = try? parse(text), let entries = try? TOMLLite.parse(text) else { return config }
        var c = config
        c.screens = state.screens
        if entries.contains(where: { $0.path == "border.enabled" }) { c.border.enabled = state.border.enabled }
        return c
    }

    public static let defaultFileText = """
    # Kosmonavt settings. Reload from the menu bar menu after a change.

    # Space between windows and around the screen, in points.
    gap = 8

    # Apps whose windows always float (bundle IDs; find one with: osascript -e 'id of app "Name"').
    float = ["local.minideck", "com.apple.systempreferences", "com.apple.ActivityMonitor"]

    # The focus border around the focused window (⌃⌥B turns it on and off).
    [border]
    enabled = true
    color = "accent"    # "accent" (the system accent colour) or "#RRGGBB"
    width = 2
    opacity = 0.7
    radius = 12
    float = "dashed"    # the focused floating window: "dashed", "solid" or "off"

    # Shortcuts: uncomment a line to change it. Modifiers ctrl, alt (opt), shift, cmd; keys a-z, 0-9,
    # left, right, up, down, =, -, space, return, tab, escape.
    [shortcuts]
    \(Action.allCases.map { "# \($0.configName) = \"\(Action.defaultText[$0]!)\"" }.joined(separator: "\n"))

    # Tile/Free per screen (⌃⌥T) and the border on/off (⌃⌥B) are saved by Kosmonavt in state.toml, next to this file.

    """
}

extension KeyCombo {
    private static let mods: [String: UInt32] = ["ctrl": 4096, "control": 4096, "alt": 2048, "opt": 2048, "option": 2048,
                                                 "shift": 512, "cmd": 256, "command": 256]
    private static let keys: [String: UInt32] = {
        var k: [String: UInt32] = ["left": 123, "right": 124, "down": 125, "up": 126, "=": 24, "equal": 24, "-": 27,
                                   "minus": 27, "space": 49, "return": 36, "enter": 36, "tab": 48, "escape": 53, "esc": 53]
        let letters: [(String, UInt32)] = [("a", 0), ("s", 1), ("d", 2), ("f", 3), ("h", 4), ("g", 5), ("z", 6), ("x", 7),
            ("c", 8), ("v", 9), ("b", 11), ("q", 12), ("w", 13), ("e", 14), ("r", 15), ("y", 16), ("t", 17), ("o", 31),
            ("u", 32), ("i", 34), ("p", 35), ("l", 37), ("j", 38), ("k", 40), ("n", 45), ("m", 46)]
        let digits: [(String, UInt32)] = [("1", 18), ("2", 19), ("3", 20), ("4", 21), ("5", 23), ("6", 22), ("7", 26),
                                          ("8", 28), ("9", 25), ("0", 29)]
        for (n, c) in letters + digits { k[n] = c }
        return k
    }()

    /// `"ctrl+alt+left"` → a combo. At least one modifier; unknown names → nil.
    public static func parse(_ s: String) -> KeyCombo? {
        let parts = s.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, let key = keys[parts.last!] else { return nil }
        var m: UInt32 = 0
        for p in parts.dropLast() {
            guard let v = mods[p] else { return nil }
            m |= v
        }
        return KeyCombo(keyCode: key, modifiers: m)
    }
}

extension Action {
    /// The action's name in the config's `[shortcuts]` table.
    public var configName: String {
        switch self {
        case .moveLeft: "move_left"
        case .moveRight: "move_right"
        case .moveToScreen1: "move_to_screen_1"
        case .moveToScreen2: "move_to_screen_2"
        case .moveToScreen3: "move_to_screen_3"
        case .swapUp: "swap_up"
        case .swapDown: "swap_down"
        case .toggleScreenMode: "toggle_screen_mode"
        case .pauseAll: "pause_all"
        case .toggleBorder: "toggle_border"
        case .toggleFloat: "toggle_float"
        case .evenSplits: "even_splits"
        case .toggleZoom: "toggle_zoom"
        case .flipSplit: "flip_split"
        case .showShortcuts: "show_shortcuts"
        }
    }

    public init?(configName: String) {
        guard let a = Action.allCases.first(where: { $0.configName == configName }) else { return nil }
        self = a
    }

    /// The default keys as config text.
    public static let defaultText: [Action: String] = [
        .moveLeft: "ctrl+alt+left", .moveRight: "ctrl+alt+right",
        .moveToScreen1: "ctrl+alt+1", .moveToScreen2: "ctrl+alt+2", .moveToScreen3: "ctrl+alt+3",
        .swapUp: "ctrl+alt+up", .swapDown: "ctrl+alt+down",
        .toggleScreenMode: "ctrl+alt+t", .pauseAll: "ctrl+alt+shift+t",
        .toggleBorder: "ctrl+alt+b", .toggleFloat: "ctrl+alt+f", .evenSplits: "ctrl+alt+=",
        .toggleZoom: "ctrl+alt+return", .flipSplit: "ctrl+alt+r", .showShortcuts: "ctrl+alt+h",
    ]

    /// The keys to register: the defaults, with the config's valid entries on top, no key bound twice. Pause always
    /// keeps its key (the emergency stop); a key set in the config wins over a default, which is then dropped; of
    /// two config entries on one key, the first by name wins. Everything refused or dropped comes back in `bad`.
    public static func bindings(from shortcuts: [String: String]) -> (keys: [Action: KeyCombo], bad: [String]) {
        var bad: [String] = []
        var explicit: [Action: KeyCombo] = [:]
        // pause_all first, so its key is known before the others claim theirs.
        let names = shortcuts.keys.sorted { ($0 == "pause_all" ? 0 : 1, $0) < ($1 == "pause_all" ? 0 : 1, $1) }
        for name in names {
            guard let a = Action(configName: name), let combo = KeyCombo.parse(shortcuts[name]!) else { bad.append(name); continue }
            let pauseKey = explicit[.pauseAll] ?? defaults[.pauseAll]
            if a != .pauseAll, combo == pauseKey { bad.append(name); continue }
            if explicit.values.contains(combo) { bad.append(name); continue }
            explicit[a] = combo
        }
        var keys = defaults.merging(explicit) { $1 }
        for (a, combo) in defaults where explicit[a] == nil && explicit.contains(where: { $0.key != a && $0.value == combo }) {
            keys[a] = nil
            bad.append(a.configName)
        }
        return (keys, bad.sorted())
    }
}
