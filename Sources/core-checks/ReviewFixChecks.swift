import CoreGraphics
import KosmonavtCore

/// Cases the Phase 1 review found unchecked.
func reviewFixChecks() {
    // ⌃⌥←/→ only reaches screens beside this one, not above or below (built-in screen under an offset external).
    let builtIn = (id: "L", frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
    let above = (id: "E", frame: CGRect(x: -300, y: -1440, width: 2560, height: 1440))
    checkEqual(ScreenOrder.inDirection(from: "L", toward: .right, in: [builtIn, above]), [], "screen above isn't 'right'")
    checkEqual(ScreenOrder.inDirection(from: "L", toward: .left, in: [builtIn, above]), [], "screen above isn't 'left'")
    checkEqual(ScreenOrder.inDirection(from: "L", toward: .top, in: [builtIn, above]), ["E"], "screen above is 'top'")

    // Odd sizes: the spiral must not depend on a 1 pt rounding difference.
    let odd = CGRect(x: 0, y: 0, width: 1001, height: 601)
    var t = LayoutTree()
    for w: WindowKey in [1, 2, 3] { t.insert(w, splitting: nil, side: nil, area: odd) }
    checkEqual(t.frames(in: odd, gap: 0)[1]?.height, 601, "odd area: third window splits 2, not 1")

    // Degenerate areas give no frames rather than infinite or negative ones.
    var one = LayoutTree(); one.insert(1, splitting: nil, side: nil, area: .zero)
    checkEqual(one.frames(in: .zero, gap: 8), [:], "zero area: no frames")
    var two = LayoutTree()
    let tiny = CGRect(x: 0, y: 0, width: 20, height: 20)
    for w: WindowKey in [1, 2] { two.insert(w, splitting: nil, side: nil, area: tiny) }
    checkEqual(two.frames(in: tiny, gap: 8), [:], "area too small for its tiles: no frames")

    // A window that refuses its size is shifted back onto its screen.
    let usable = CGRect(x: 0, y: 30, width: 1920, height: 1050)
    checkEqual(Geometry.shiftedInside(CGRect(x: 1446, y: 38, width: 736, height: 500), usable),
               CGRect(x: 1184, y: 38, width: 736, height: 500), "refused size: shifted left to stay on screen")
    checkEqual(Geometry.shiftedInside(CGRect(x: 100, y: 900, width: 400, height: 400), usable),
               CGRect(x: 100, y: 680, width: 400, height: 400), "refused size: shifted up")
    checkEqual(Geometry.shiftedInside(CGRect(x: 500, y: 38, width: 3000, height: 500), usable).minX, 0,
               "wider than the screen: pinned to its left edge")
}

/// Open and Save panels: AppKit's identifiers for their windows, read through Accessibility.
func filePanelChecks() {
    check(FilePanel.isPanel(identifier: "open-panel"), "file panel: Open")
    check(FilePanel.isPanel(identifier: "save-panel"), "file panel: Save")
    check(!FilePanel.isPanel(identifier: nil), "file panel: a window without an identifier")
    check(!FilePanel.isPanel(identifier: "_NS:34"), "file panel: another identifier")
}

/// An area that can't fit its tiles has none to split: inserting fails and says so, and leaves the tree as it was.
func noRoomChecks() {
    let tiny = CGRect(x: 0, y: 0, width: 20, height: 20)
    let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
    var empty = LayoutTree()
    check(empty.insert(1, splitting: nil, side: nil, area: tiny), "no room: the first window always goes in")
    var t = empty
    check(!t.insert(2, splitting: nil, side: nil, area: tiny), "no room: insert reports failure")
    checkEqual(t.windows, [1], "no room: tree unchanged after a failed insert")
    check(!t.insert(2, splitting: 1, side: .right, area: tiny), "no room: insert with a target reports failure")

    var two = LayoutTree()
    two.insert(1, splitting: nil, side: nil, area: area)
    two.insert(2, splitting: nil, side: nil, area: area)
    var fill = two
    check(!apply(.fill, to: &fill, dragged: 3, area: tiny), "no room: apply(.fill) of a new window fails")
    checkEqual(fill, two, "no room: apply(.fill) leaves the tree unchanged")
    var own = two
    check(!apply(.split(2, .left), to: &own, dragged: 1, area: tiny), "no room: apply(.split) of its own window fails")
    checkEqual(own, two, "no room: a failed split doesn't drop the dragged window")
    checkEqual(previewFrame(for: .fill, tree: two, dragged: 3, area: tiny, gap: 0), nil, "no room: no preview")

    var ok = two
    check(apply(.split(2, .bottom), to: &ok, dragged: 3, area: area), "room: apply(.split) succeeds")
    checkEqual(ok.windows, [1, 2, 3], "room: apply(.split) adds the window")
    var alone = LayoutTree()
    check(apply(.fill, to: &alone, dragged: 1, area: tiny), "fill an empty tree: always fits")
}

func zoomChecks() {
    let area = CGRect(x: 0, y: 0, width: 1000, height: 800)
    var tree = LayoutTree()
    tree.insert(1, splitting: nil, side: nil, area: area)
    tree.insert(2, splitting: 1, side: .right, area: area)
    let plain = tree.frames(in: area, gap: 8)
    let zoomed = tree.frames(in: area, gap: 8, zoomed: 2)
    checkEqual(zoomed[2], CGRect(x: 8, y: 8, width: 984, height: 784), "zoom: the zoomed window fills the screen inside the gap")
    checkEqual(zoomed[1], plain[1], "zoom: the others keep their tiles")
    checkEqual(tree.frames(in: area, gap: 8, zoomed: 9), plain, "zoom: a window not in the tree changes nothing")
    checkEqual(tree.frames(in: area, gap: 8, zoomed: nil), plain, "zoom: none")
}
