import CoreGraphics
import KosmonavtCore

func actionChecks() {
    let ctrlOpt: UInt32 = 4096 | 2048
    checkEqual(Set(Action.defaults.keys), Set(Action.allCases), "every action has a default key")
    checkEqual(Set(Action.defaults.values).count, Action.allCases.count, "no two actions share a key")
    checkEqual(Action.allCases.count, 15, "fifteen actions")
    checkEqual(Action.defaults[.moveLeft], KeyCombo(keyCode: 123, modifiers: ctrlOpt), "⌃⌥←")
    checkEqual(Action.defaults[.moveRight], KeyCombo(keyCode: 124, modifiers: ctrlOpt), "⌃⌥→")
    checkEqual(Action.defaults[.moveToScreen1], KeyCombo(keyCode: 18, modifiers: ctrlOpt), "⌃⌥1")
    checkEqual(Action.defaults[.moveToScreen2], KeyCombo(keyCode: 19, modifiers: ctrlOpt), "⌃⌥2")
    checkEqual(Action.defaults[.moveToScreen3], KeyCombo(keyCode: 20, modifiers: ctrlOpt), "⌃⌥3")
    checkEqual(Action.defaults[.swapUp], KeyCombo(keyCode: 126, modifiers: ctrlOpt), "⌃⌥↑")
    checkEqual(Action.defaults[.swapDown], KeyCombo(keyCode: 125, modifiers: ctrlOpt), "⌃⌥↓")
    checkEqual(Action.defaults[.toggleScreenMode], KeyCombo(keyCode: 17, modifiers: ctrlOpt), "⌃⌥T")
    checkEqual(Action.defaults[.pauseAll], KeyCombo(keyCode: 17, modifiers: ctrlOpt | 512), "⌃⌥⇧T")
    checkEqual(Action.defaults[.toggleBorder], KeyCombo(keyCode: 11, modifiers: ctrlOpt), "⌃⌥B")
    checkEqual(Action.defaults[.toggleFloat], KeyCombo(keyCode: 3, modifiers: ctrlOpt), "⌃⌥F")
    checkEqual(Action.defaults[.evenSplits], KeyCombo(keyCode: 24, modifiers: ctrlOpt), "⌃⌥=")
    checkEqual(Action.defaults[.toggleZoom], KeyCombo(keyCode: 36, modifiers: ctrlOpt), "⌃⌥Return")
    checkEqual(Action.toggleZoom.configName, "toggle_zoom", "zoom's config name")
    checkEqual(Action.defaults[.toggleFloat], KeyCombo(keyCode: 3, modifiers: ctrlOpt), "⌃⌥F stays Float")
    checkEqual(Action.defaults[.flipSplit], KeyCombo(keyCode: 15, modifiers: ctrlOpt), "⌃⌥R")
    checkEqual(Action.defaults[.showShortcuts], KeyCombo(keyCode: 4, modifiers: ctrlOpt), "⌃⌥H")
    for a in Action.allCases {
        check(!Action.defaults[a]!.symbols.contains("key "), "\(a.configName): default key has a symbol")
        check(!a.title.isEmpty, "\(a.configName): has a title")
    }
    checkEqual(Action.defaults[.pauseAll]!.symbols, "⌃⌥⇧T", "symbols: ⌃⌥⇧T")
    checkEqual(Action.defaults[.moveLeft]!.symbols, "⌃⌥←", "symbols: ⌃⌥←")
    checkEqual(Action.defaults[.toggleZoom]!.symbols, "⌃⌥Return", "symbols: ⌃⌥Return")
    checkEqual(KeyCombo.parse("cmd+shift+k")!.symbols, "⇧⌘K", "symbols: ⇧⌘K")
    checkEqual(KeyCombo.parse("ctrl+alt+b")!.symbols, "⌃⌥B", "symbols: B (code 11)")

    // ⌃⌥R: the focused window's split turns the other way.
    let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
    var t = LayoutTree()
    for w: WindowKey in [1, 2, 3] { t.insert(w, splitting: nil, side: nil, area: area) }   // 1 | (2 / 3)
    t.remove(1)                                                                            // 2 / 3, stacked
    checkEqual(t.frames(in: area, gap: 0)[2], CGRect(x: 0, y: 0, width: 1000, height: 300), "after a close: stacked")
    check(t.flipSplit(of: 3, area: area), "flip: done")
    checkEqual(t.frames(in: area, gap: 0), [2: CGRect(x: 0, y: 0, width: 500, height: 600),
                                           3: CGRect(x: 500, y: 0, width: 500, height: 600)], "flip: side by side, order kept")
    check(t.flipSplit(of: 2, area: area), "flip back: done")
    checkEqual(t.frames(in: area, gap: 0)[3], CGRect(x: 0, y: 300, width: 1000, height: 300), "flip back: stacked")
    var three = LayoutTree()
    for w: WindowKey in [1, 2, 3] { three.insert(w, splitting: nil, side: nil, area: area) }
    _ = three.flipSplit(of: 2, area: area)                                                 // 1 | (2 | 3)
    checkEqual(three.frames(in: area, gap: 0)[1], CGRect(x: 0, y: 0, width: 500, height: 600), "flip: only its own split")
    checkEqual(three.frames(in: area, gap: 0)[3], CGRect(x: 750, y: 0, width: 250, height: 600), "flip: inner split side by side")
    var one = LayoutTree()
    one.insert(1, splitting: nil, side: nil, area: area)
    check(!one.flipSplit(of: 1, area: area), "flip: a lone window has no split")
    check(!three.flipSplit(of: 9, area: area), "flip: unknown window")
}
