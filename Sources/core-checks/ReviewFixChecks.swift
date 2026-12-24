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

/// There's a tile to split, but the halves would be slivers: refused, or `frames` is empty and the Space stops tiling.
func narrowSplitChecks() {
    let narrow = CGRect(x: 0, y: 0, width: 100, height: 60)
    var two = LayoutTree()
    check(two.insert(1, splitting: nil, side: nil, area: narrow), "narrow: first window")
    check(two.insert(2, splitting: nil, side: nil, area: narrow), "narrow: two halves of 50 fit")
    var t = two
    check(!t.insert(3, splitting: 1, side: .right, area: narrow), "narrow: splitting a 50 pt tile is refused")
    checkEqual(t, two, "narrow: a refused split leaves the tree unchanged")
    var edge = two
    check(!apply(.screenEdge(.left), to: &edge, dragged: 3, area: narrow), "narrow: a screen side that leaves slivers is refused")
    checkEqual(edge, two, "narrow: a refused screen side leaves the tree unchanged")
    var own = two
    check(apply(.screenEdge(.right), to: &own, dragged: 1, area: narrow), "narrow: its own window to a side still fits")
    checkEqual(own.windows, [2, 1], "narrow: its own window moved to the right side")

    // Room is judged with the gap the frames are applied with: 100 wide halves into 50s, but into 38s with a gap of 8.
    var gapped = LayoutTree()
    gapped.insert(1, splitting: nil, side: nil, area: narrow, gap: 8)
    check(!gapped.insert(2, splitting: nil, side: .right, area: narrow, gap: 8), "narrow: the gap counts")
    check(!gapped.insertAtScreenEdge(2, side: .left, area: narrow, gap: 8), "narrow: the gap counts at a screen side")
}

/// Moving, turning or evening out dividers never leaves a tile too small to apply: refused, the tree as it was.
func sliverChecks() {
    func row(_ width: CGFloat, _ height: CGFloat) -> (tree: LayoutTree, area: CGRect) {   // 1 | 2
        let area = CGRect(x: 0, y: 0, width: width, height: height)
        var t = LayoutTree()
        for w: WindowKey in [1, 2] { t.insert(w, splitting: nil, side: .right, area: area) }
        return (t, area)
    }
    let (two, area) = row(200, 100)
    var resized = two
    resized.resize(1, to: CGRect(x: 0, y: 0, width: 190, height: 100), area: area, gap: 0)   // 170 | 30 at the 0.85 limit
    checkEqual(resized, two, "sliver: a resize that leaves the neighbour 30 pt is refused")
    resized.resize(1, to: CGRect(x: 0, y: 0, width: 160, height: 100), area: area, gap: 0)
    checkEqual(resized.frames(in: area, gap: 0)[2]?.width, 40, "sliver: a resize that leaves 40 pt is taken")
    var gapped = two
    gapped.resize(1, to: CGRect(x: 8, y: 8, width: 140, height: 84), area: area, gap: 8)     // 140 | 36
    checkEqual(gapped, two, "sliver: the gap counts in a resize")

    var room = two
    check(!room.makeRoom(for: 1, size: CGSize(width: 190, height: 100), area: area, gap: 0), "sliver: make room says no")
    checkEqual(room, two, "sliver: make room leaves the tree unchanged")

    let (low, lowArea) = row(200, 70)
    var flipped = low
    check(!flipped.flipSplit(of: 1, area: lowArea), "sliver: a flip into 35 pt rows is refused")
    checkEqual(flipped, low, "sliver: a refused flip leaves the tree unchanged")
    var flippedGap = row(200, 100).tree
    check(!flippedGap.flipSplit(of: 1, area: area, gap: 8), "sliver: the gap counts in a flip (38 pt rows)")

    var (uneven, narrow) = row(150, 70)                                                       // 1 | 3 | 2, 50 pt each
    uneven.resize(1, to: CGRect(x: 0, y: 0, width: 100, height: 70), area: narrow, gap: 0)
    check(uneven.insert(3, splitting: 1, side: .right, area: narrow), "sliver: three tiles of 50 fit")
    let before = uneven
    check(!uneven.resetRatios(area: narrow), "sliver: even splits into 37.5 pt tiles are refused")
    checkEqual(uneven, before, "sliver: refused even splits leave the tree unchanged")
}

/// The focused tile is too narrow to split but the largest one isn't: a new window goes there instead of floating.
func largestTileFallbackChecks() {
    let area = CGRect(x: 0, y: 0, width: 200, height: 70)
    var two = LayoutTree()                                                                    // 1 (50) | 2 (150)
    for w: WindowKey in [1, 2] { two.insert(w, splitting: nil, side: .right, area: area) }
    two.resize(1, to: CGRect(x: 0, y: 0, width: 50, height: 70), area: area, gap: 0)
    var t = two
    check(t.insert(3, splitting: 1, side: nil, area: area), "fallback: a new window finds the largest tile")
    checkEqual(t.frames(in: area, gap: 0), [1: CGRect(x: 0, y: 0, width: 50, height: 70), 2: CGRect(x: 50, y: 0, width: 75, height: 70),
                                            3: CGRect(x: 125, y: 0, width: 75, height: 70)], "fallback: it splits the largest tile")
    var asked = two
    check(!asked.insert(3, splitting: 1, side: .right, area: area), "fallback: a drop on a tile's side doesn't go elsewhere")
    checkEqual(asked, two, "fallback: a refused drop leaves the tree unchanged")
    check(!t.insert(4, splitting: 1, side: nil, area: area), "fallback: no tile has room, so it still says no")
}

/// A floating window put in the middle of its screen.
func centredChecks() {
    let usable = CGRect(x: 100, y: 50, width: 1000, height: 600)
    checkEqual(Geometry.centred(CGSize(width: 400, height: 300), in: usable, margin: 8),
               CGRect(x: 400, y: 200, width: 400, height: 300), "centred: keeps its size")
    checkEqual(Geometry.centred(CGSize(width: 3000, height: 3000), in: usable, margin: 0), usable, "centred: too big, no margin")
    checkEqual(Geometry.centred(CGSize(width: 3000, height: 3000), in: usable, margin: 8),
               CGRect(x: 108, y: 58, width: 984, height: 584), "centred: too big, inside the margin")
}

/// A resize that moves two dividers of the same axis: both edges land where asked, whichever divider is the outer one.
func twoEdgeResizeChecks() {
    let area = CGRect(x: 0, y: 0, width: 1000, height: 1000)
    for (first, second) in [(Side.right, Side.bottom), (.bottom, .right)] {
        let wide = first == .right
        func r(_ start: CGFloat, _ length: CGFloat) -> CGRect {
            wide ? CGRect(x: start, y: 0, width: length, height: 1000) : CGRect(x: 0, y: start, width: 1000, height: length)
        }
        var leftOuter = LayoutTree()                                   // 1 | (2 | 3): 2's near divider is the outer one
        leftOuter.insert(1, splitting: nil, side: nil, area: area)
        leftOuter.insert(2, splitting: 1, side: first, area: area)
        leftOuter.insert(3, splitting: 2, side: first, area: area)
        leftOuter.resize(2, to: r(400, 300), area: area, gap: 0)
        checkEqual(leftOuter.frames(in: area, gap: 0), [1: r(0, 400), 2: r(400, 300), 3: r(700, 300)],
                   "two edges, \(second == .bottom ? "side by side" : "stacked"): outer divider first")
        var rightOuter = LayoutTree()                                  // (1 | 2) | 3: 2's far divider is the outer one
        rightOuter.insert(1, splitting: nil, side: nil, area: area)
        rightOuter.insert(3, splitting: 1, side: first, area: area)
        rightOuter.insert(2, splitting: 1, side: first, area: area)
        rightOuter.resize(2, to: r(300, 300), area: area, gap: 0)
        checkEqual(rightOuter.frames(in: area, gap: 0), [1: r(0, 300), 2: r(300, 300), 3: r(600, 400)],
                   "two edges, \(second == .bottom ? "side by side" : "stacked"): outer divider last")
    }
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
