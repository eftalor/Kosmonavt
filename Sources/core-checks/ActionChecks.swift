import CoreGraphics
import KosmonavtCore

func actionChecks() {
    let ctrlOpt: UInt32 = 4096 | 2048
    checkEqual(Set(Action.defaults.keys), Set(Action.allCases), "every action has a default key")
    checkEqual(Set(Action.defaults.values).count, Action.allCases.count, "no two actions share a key")
    checkEqual(Action.allCases.count, 13, "thirteen actions")
    checkEqual(Action.defaults[.moveLeft], KeyCombo(keyCode: 123, modifiers: ctrlOpt), "⌃⌥←")
    checkEqual(Action.defaults[.moveRight], KeyCombo(keyCode: 124, modifiers: ctrlOpt), "⌃⌥→")
    checkEqual(Action.defaults[.moveToScreen1], KeyCombo(keyCode: 18, modifiers: ctrlOpt), "⌃⌥1")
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
}
