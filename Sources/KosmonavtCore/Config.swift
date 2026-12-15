import CoreGraphics
import Foundation

public enum ScreenMode: String, Sendable, Equatable { case tile, free }

public struct BorderStyle: Sendable, Equatable {
    public var enabled: Bool
    public var color: String      // "accent" or "#RRGGBB"
    public var width: CGFloat
    public var opacity: CGFloat
    public var radius: CGFloat
    public init(enabled: Bool, color: String, width: CGFloat, opacity: CGFloat, radius: CGFloat) {
        self.enabled = enabled; self.color = color; self.width = width; self.opacity = opacity; self.radius = radius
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
            func string() throws(ConfigError) -> String {
                guard case .string(let s) = e.value else { throw ConfigError(line: e.line, message: "\(e.path) needs \"text\"") }
                return s
            }
            switch e.path {
            case "gap": c.gap = try number()
            case "float":
                guard case .strings(let a) = e.value else { throw ConfigError(line: e.line, message: "float needs [\"bundle.id\", ...]") }
                c.float = a
            case "border.enabled":
                guard case .bool(let b) = e.value else { throw ConfigError(line: e.line, message: "border.enabled needs true or false") }
                c.border.enabled = b
            case "border.color": c.border.color = try string()
            case "border.width": c.border.width = try number()
            case "border.opacity": c.border.opacity = try number()
            case "border.radius": c.border.radius = try number()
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

    /// The `[screens]` table as the app writes it back (it replaces only this table in the file).
    public static func screensTable(_ screens: [String: ScreenMode]) -> String {
        (["[screens]"] + screens.keys.sorted().map { "\"\($0)\" = \"\(screens[$0]!.rawValue)\"" }).joined(separator: "\n")
    }

    /// `text` with its `[screens]` table (to the next table or the end) replaced by `screens`, or appended.
    public static func replacingScreens(in text: String, with screens: [String: ScreenMode]) -> String {
        var lines = text.components(separatedBy: "\n")
        let table = screensTable(screens).components(separatedBy: "\n")
        if let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "[screens]" }) {
            var end = start + 1
            while end < lines.count, !lines[end].trimmingCharacters(in: .whitespaces).hasPrefix("[") { end += 1 }
            lines.replaceSubrange(start..<end, with: table + (end < lines.count ? [""] : []))
            return lines.joined(separator: "\n")
        }
        return text + (text.hasSuffix("\n") || text.isEmpty ? "" : "\n") + "\n" + table.joined(separator: "\n") + "\n"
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

    # Shortcuts: uncomment a line to change it. Modifiers ctrl, alt (opt), shift, cmd; keys a-z, 0-9,
    # left, right, up, down, =, -, space, return, tab, escape.
    [shortcuts]
    \(Action.allCases.map { "# \($0.configName) = \"\(Action.defaultText[$0]!)\"" }.joined(separator: "\n"))

    # Tile or Free per screen, by display ID. Written by Kosmonavt when you switch a screen with ⌃⌥T.
    [screens]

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
    ]

    /// The keys to register: the defaults, with the config's valid entries on top. Bad entries come back in `bad`.
    public static func bindings(from shortcuts: [String: String]) -> (keys: [Action: KeyCombo], bad: [String]) {
        var keys = defaults
        var bad: [String] = []
        for (name, text) in shortcuts {
            guard let a = Action(configName: name), let combo = KeyCombo.parse(text) else { bad.append(name); continue }
            keys[a] = combo
        }
        return (keys, bad.sorted())
    }
}
