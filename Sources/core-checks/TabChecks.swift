import CoreGraphics
import KosmonavtCore

/// macOS tabs: the visible tab takes the tile of the one it hides.
func tabChecks() {
    check(HiddenTab.isHidden(onScreen: false, spaces: [], listed: false), "tab: behind another one")
    check(!HiddenTab.isHidden(onScreen: true, spaces: [116], listed: true), "tab: an ordinary window")
    check(!HiddenTab.isHidden(onScreen: false, spaces: [2], listed: false), "tab: a window on another Space")
    check(!HiddenTab.isHidden(onScreen: false, spaces: [], listed: true), "tab: on no Space, but its app lists it")
    check(!HiddenTab.isHidden(onScreen: true, spaces: [], listed: false), "tab: a new window, on no Space yet")
    check(!HiddenTab.isHidden(onScreen: nil, spaces: [], listed: false), "tab: a closed window isn't a hidden one")

    let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
    var before = LayoutTree()
    for w: WindowKey in [1, 2, 3] { before.insert(w, splitting: nil, side: nil, area: area) }   // 1 | (2 / 3)
    before.resize(1, to: CGRect(x: 0, y: 0, width: 300, height: 600), area: area, gap: 0)
    var expected = before
    expected.swap(1, 9)

    // ⌘T: the new tab got a tile of its own before the old one was seen to be hidden.
    var opened = before
    opened.insert(9, splitting: 1, side: nil, area: area)
    opened.takeTile(of: 1, by: 9)
    checkEqual(opened, expected, "tab: a new one takes the hidden one's tile, the layout as before")
    var elsewhere = before
    elsewhere.insert(9, splitting: 3, side: nil, area: area)
    elsewhere.takeTile(of: 1, by: 9)
    checkEqual(elsewhere, expected, "tab: so does one that was tiled elsewhere")

    // Back to the first tab, which has no tile now.
    var back = expected
    back.takeTile(of: 9, by: 1)
    checkEqual(back, before, "tab: switching back restores the layout")

    var none = before
    none.takeTile(of: 7, by: 2)
    checkEqual(none, before, "tab: no hidden tab in the tree, nothing changes")
    none.takeTile(of: 2, by: 2)
    checkEqual(none, before, "tab: a window doesn't replace itself")
}
