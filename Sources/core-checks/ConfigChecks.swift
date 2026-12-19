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

    // Floating windows: a dashed border by default, or solid, or none.
    checkEqual(Config().border.float, .dashed, "floating windows: dashed by default")
    checkEqual(parse("[border]\nfloat = \"solid\"")?.border.float, .solid, "float border solid")
    checkEqual(parse("[border]\nfloat = \"off\"")?.border.float, .off, "float border off")
    var floatErr = ""
    do { _ = try Config.parse("[border]\nfloat = \"wavy\"") } catch { floatErr = error.message }
    checkEqual(floatErr, "border float is \"dashed\", \"solid\" or \"off\"", "float border: unknown style refused")
    checkEqual(try? Config.parse(Config.defaultFileText).border.float, .dashed, "default file says dashed")

    // state.toml, written whole by the app: Tile/Free per screen and the border on/off from ⌃⌥B.
    let st = Config.applyingState(Config.stateText(screens: ["A": .free, "B": .tile], borderEnabled: false), to: Config())
    checkEqual(st.screens, ["A": .free, "B": .tile], "state: screens round trip")
    checkEqual(st.border.enabled, false, "state: border off round trip")
    var offInConfig = Config(); offInConfig.border.enabled = false; offInConfig.border.width = 3
    let kept = Config.applyingState(Config.stateText(screens: [:], borderEnabled: nil), to: offInConfig)
    checkEqual(kept.border.enabled, false, "state without a border line keeps config.toml's")
    checkEqual(kept.border.width, 3, "state never touches the border's look")
    checkEqual(Config.applyingState("gap = [[", to: offInConfig).border.width, 3, "unreadable state: config unchanged")
    let b = Action.bindings(from: ["move_left": "ctrl+alt+j", "fly": "ctrl+x", "swap_up": "nonsense"])
    checkEqual(b.keys[.moveLeft], KeyCombo(keyCode: 38, modifiers: 4096 | 2048), "a shortcut from the config")
    checkEqual(b.keys[.swapUp], Action.defaults[.swapUp], "a bad entry keeps the default")
    checkEqual(b.bad, ["fly", "swap_up"], "bad entries listed")

    // Phase 3 review.
    checkEqual(parse("# hi\r\ngap = 12\r\n[border]\r\nwidth = 3\r\n")?.gap, 12, "CRLF line endings")
    checkEqual(parse("float = [\u{201C}com.foo\u{201D}]")?.float, ["com.foo"], "curly quotes from TextEdit")
    checkEqual(parse("[border]\ncolor = \u{201C}#FF9500\u{201D}")?.border.color, "#FF9500", "curly quotes in a string")
    var gapLine: Int?
    do { _ = try Config.parse("gap = -8") } catch { gapLine = error.line }
    checkEqual(gapLine, 1, "a negative gap: error")
    var bigGap: Int?
    do { _ = try Config.parse("\ngap = 1e400") } catch { bigGap = error.line }
    checkEqual(bigGap, 2, "a huge gap: error")
    // Shortcut collisions: pause always keeps its key; a key set in the config wins over a default.
    let clash = Action.bindings(from: ["move_left": "ctrl+alt+shift+t"])
    checkEqual(clash.keys[.pauseAll], Action.defaults[.pauseAll], "pause keeps its key")
    checkEqual(clash.keys[.moveLeft], Action.defaults[.moveLeft], "a shortcut taking pause's key is refused")
    checkEqual(clash.bad, ["move_left"], "and reported")
    let steal = Action.bindings(from: ["toggle_float": "ctrl+alt+t"])
    checkEqual(steal.keys[.toggleFloat], KeyCombo(keyCode: 17, modifiers: 4096 | 2048), "the config's key wins")
    checkEqual(steal.keys[.toggleScreenMode], nil, "the default it took is dropped")
    checkEqual(steal.bad, ["toggle_screen_mode"], "and reported")
    let twice = Action.bindings(from: ["swap_up": "ctrl+alt+k", "swap_down": "ctrl+alt+k"])
    checkEqual(Set(twice.keys.values).count, twice.keys.count, "no key bound twice")
    checkEqual(twice.bad, ["swap_up"], "of two config entries on one key, the later name is refused")

    // Phase 4 review: border numbers must be finite and sane (a NaN could crash at every launch).
    for (text, name) in [("[border]\nwidth = nan", "border width nan"), ("[border]\nradius = nan", "border radius nan"),
                         ("[border]\nopacity = inf", "border opacity inf"), ("[border]\nwidth = 50", "border width 50"),
                         ("[border]\nopacity = 2", "border opacity 2"), ("[border]\nradius = -1", "border radius -1")] {
        var line: Int?
        do { _ = try Config.parse(text) } catch { line = error.line }
        checkEqual(line, 2, name + ": error")
    }
    checkEqual(parse("[border]\nwidth = 3\nopacity = 0.5\nradius = 0")?.border.width, 3, "sane border values pass")
}

/// Which border a focused floating window gets (phase 5 review: none on Free screens).
func floatBorderChecks() {
    let dashed = Config().border
    var solid = dashed; solid.float = .solid
    var off = dashed; off.float = .off
    checkEqual(dashed.forFloating(reason: "small", onFreeScreen: false), .dashed, "float border: small window, dashed")
    checkEqual(dashed.forFloating(reason: "on the float list", onFreeScreen: true), BorderLook.none, "float border: none on a Free screen")
    checkEqual(dashed.forFloating(reason: "not a standard window", onFreeScreen: false), BorderLook.none, "float border: none on a dialog")
    checkEqual(dashed.forFloating(reason: nil, onFreeScreen: false), BorderLook.none, "float border: none when not seen")
    checkEqual(solid.forFloating(reason: "floated by hand", onFreeScreen: false), .solid, "float border: solid when set")
    checkEqual(off.forFloating(reason: "floated by hand", onFreeScreen: false), BorderLook.none, "float border: none when off")
}
