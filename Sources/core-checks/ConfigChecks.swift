import CoreGraphics
import KosmonavtCore

func configChecks() {
    func parse(_ s: String) -> Config? { try? Config.parse(s) }
    checkEqual(parse(Config.defaultFileText), Config(), "the default file parses to the defaults")
    checkEqual(Config().gap, 8, "default gap 8")
    checkEqual(Config().border, BorderStyle(enabled: true, color: "accent", width: 2, opacity: 0.7, radius: 12), "default border")
    checkEqual(parse("gap = 4")?.gap, 4, "gap = 4")
    checkEqual(parse("# a comment\n\ngap = 4.5 # trailing")?.gap, 4.5, "comments and decimals")
    checkEqual(parse("[border]\nenabled = false")?.border.enabled, false, "border off")
    checkEqual(parse("[border]\ncolor = \"#FF8800\"\nwidth = 3")?.border, BorderStyle(enabled: true, color: "#FF8800", width: 3, opacity: 0.7, radius: 12), "border colour and width")
    checkEqual(parse("float = [\"com.foo\", \"com.bar\"]")?.float, ["com.foo", "com.bar"], "float list")
    checkEqual(parse("float = []")?.float, [], "empty float list")
    checkEqual(parse("[screens]\n\"UUID-1\" = \"free\"")?.screens, ["UUID-1": .free], "a Free screen")
    checkEqual(parse("[shortcuts]\nmove_left = \"ctrl+alt+h\"")?.shortcuts, ["move_left": "ctrl+alt+h"], "a shortcut")
    checkEqual(parse("gap = 4\nnope = 1\n[weird]\nx = 2")?.unknownKeys, ["nope", "weird.x"], "unknown keys are listed, not fatal")
    var line: Int?
    do { _ = try Config.parse("gap = ") } catch { line = error.line }
    checkEqual(line, 1, "a broken line: error on line 1")
    var line3: Int?
    do { _ = try Config.parse("gap = 4\n[border]\nwidth = \"wide\"") } catch { line3 = error.line }
    checkEqual(line3, 3, "a wrong type: error on its line")
    var badScreen: Int?
    do { _ = try Config.parse("[screens]\nX = \"sideways\"") } catch { badScreen = error.line }
    checkEqual(badScreen, 2, "a screen mode that isn't tile or free: error")

    // Shortcut strings, as in Spaceman's config.
    checkEqual(KeyCombo.parse("ctrl+alt+left"), KeyCombo(keyCode: 123, modifiers: 4096 | 2048), "ctrl+alt+left")
    checkEqual(KeyCombo.parse("ctrl+alt+shift+t"), KeyCombo(keyCode: 17, modifiers: 4096 | 2048 | 512), "ctrl+alt+shift+t")
    checkEqual(KeyCombo.parse("Cmd+Opt+="), KeyCombo(keyCode: 24, modifiers: 256 | 2048), "case and aliases")
    checkEqual(KeyCombo.parse("ctrl+alt+1"), KeyCombo(keyCode: 18, modifiers: 4096 | 2048), "a digit")
    checkEqual(KeyCombo.parse("ctrl+banana"), nil, "unknown key")
    checkEqual(KeyCombo.parse("t"), nil, "no modifier: refused")
    for a in Action.allCases {
        checkEqual(Action(configName: a.configName), a, "config name round trip: \(a.configName)")
        checkEqual(KeyCombo.parse(Action.defaultText[a] ?? ""), Action.defaults[a], "default text matches default key: \(a.configName)")
    }

    // Writing screens back replaces only the [screens] table.
    let file = "gap = 4\n[screens]\n\"OLD\" = \"free\"\n\n[border]\nwidth = 3\n"
    let written = Config.replacingScreens(in: file, with: ["A": .free, "B": .tile])
    checkEqual(parse(written)?.screens, ["A": .free, "B": .tile], "screens written back")
    checkEqual(parse(written)?.gap, 4, "other settings kept")
    checkEqual(parse(written)?.border.width, 3, "tables after [screens] kept")
    checkEqual(parse(Config.replacingScreens(in: "gap = 4", with: ["A": .free]))?.screens, ["A": .free], "a [screens] table appended")
    checkEqual(parse(Config.replacingScreens(in: Config.defaultFileText, with: ["A": .free]))?.screens, ["A": .free], "into the default file")
    check(Config.replacingScreens(in: Config.defaultFileText, with: ["A": .free]).hasSuffix("\"free\"\n"), "file still ends with a newline")
    let b = Action.bindings(from: ["move_left": "ctrl+alt+h", "fly": "ctrl+x", "swap_up": "nonsense"])
    checkEqual(b.keys[.moveLeft], KeyCombo(keyCode: 4, modifiers: 4096 | 2048), "a shortcut from the config")
    checkEqual(b.keys[.swapUp], Action.defaults[.swapUp], "a bad entry keeps the default")
    checkEqual(b.bad, ["fly", "swap_up"], "bad entries listed")
}
