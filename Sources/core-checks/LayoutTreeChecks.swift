import CoreGraphics
import KosmonavtCore

private let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
private func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

private func tree(_ ws: [WindowKey]) -> LayoutTree {
    var t = LayoutTree()
    for w in ws { t.insert(w, splitting: nil, side: nil, area: area) }
    return t
}

func layoutTreeChecks() {
    checkEqual(tree([1]).frames(in: area, gap: 0), [1: area], "one window fills")

    let two = tree([1, 2]).frames(in: area, gap: 0)
    checkEqual(two, [1: r(0, 0, 500, 600), 2: r(500, 0, 500, 600)], "second window splits wide target left/right")

    let three = tree([1, 2, 3]).frames(in: area, gap: 0)
    checkEqual(three[2], r(500, 0, 500, 300), "third splits largest: 2 on top")
    checkEqual(three[3], r(500, 300, 500, 300), "third splits largest: 3 below")
    checkEqual(three[1], r(0, 0, 500, 600), "third leaves 1 alone")

    var left = tree([1])
    left.insert(2, splitting: 1, side: .left, area: area)
    checkEqual(left.frames(in: area, gap: 0)[2], r(0, 0, 500, 600), "explicit side left")
    checkEqual(left.windows, [2, 1], "explicit side left: tree order")

    var edge = tree([1, 2])
    edge.insertAtScreenEdge(3, side: .left, area: area)
    let ef = edge.frames(in: area, gap: 0)
    checkEqual(ef[3], r(0, 0, 500, 600), "screen edge takes whole side")
    checkEqual(ef[1], r(500, 0, 250, 600), "screen edge: 1 shares right half")
    checkEqual(ef[2], r(750, 0, 250, 600), "screen edge: 2 shares right half")

    var rm = tree([1, 2, 3])
    rm.remove(3)
    checkEqual(rm.frames(in: area, gap: 0)[2], r(500, 0, 500, 600), "remove promotes sibling")
    rm.remove(1)
    checkEqual(rm.frames(in: area, gap: 0), [2: area], "remove down to one")
    rm.remove(2)
    check(rm.isEmpty, "remove last leaves empty")
    rm.remove(9)
    check(rm.isEmpty, "remove unknown is harmless")

    var sw = tree([1, 2])
    sw.swap(1, 2)
    checkEqual(sw.frames(in: area, gap: 0), [2: r(0, 0, 500, 600), 1: r(500, 0, 500, 600)], "swap exchanges frames")
    var across = tree([1, 2, 3])
    across.swap(3, 9)
    checkEqual(across.frames(in: area, gap: 0), [1: r(0, 0, 500, 600), 2: r(500, 0, 500, 300), 9: r(500, 300, 500, 300)],
               "swap with a window of another screen: it takes the tile")

    checkEqual(tree([1]).frames(in: area, gap: 8), [1: r(8, 8, 984, 584)], "gap 8: one")
    checkEqual(tree([1, 2]).frames(in: area, gap: 8), [1: r(8, 8, 488, 584), 2: r(504, 8, 488, 584)], "gap 8: two")

    var rs = tree([1, 2])
    rs.resize(1, to: r(0, 0, 950, 600), area: area, gap: 0)
    checkEqual(rs.frames(in: area, gap: 0)[1], r(0, 0, 850, 600), "resize clamps to 0.85")
    rs.resize(2, to: r(300, 0, 700, 600), area: area, gap: 0)
    checkEqual(rs.frames(in: area, gap: 0)[1], r(0, 0, 300, 600), "resize by left edge of 2")
    check(rs.resetRatios(area: area), "reset ratios: fits")
    checkEqual(rs.frames(in: area, gap: 0)[1], r(0, 0, 500, 600), "reset ratios")

    var rs3 = tree([1, 2, 3])
    rs3.resize(3, to: r(500, 200, 500, 400), area: area, gap: 0)
    checkEqual(rs3.frames(in: area, gap: 0)[2], r(500, 0, 500, 200), "resize top edge of 3 moves inner divider")
    checkEqual(rs3.frames(in: area, gap: 0)[1], r(0, 0, 500, 600), "inner resize leaves 1")

    let n = tree([1, 2, 3])
    checkEqual(n.neighbor(of: 3, toward: .top, area: area), 2, "neighbor above 3 is 2")
    checkEqual(n.neighbor(of: 1, toward: .top, area: area), nil, "nothing above 1")
    checkEqual(n.neighbor(of: 2, toward: .left, area: area), 1, "left of 2 is 1")
    checkEqual(n.neighbor(of: 1, toward: .right, area: area), 2, "right of 1: first in tree order on a tie")

    checkEqual(tree([1, 2]).largest(in: area), 2, "largest: tie goes to last in tree order")
    checkEqual(LayoutTree().largest(in: area), nil, "largest of empty")
    checkEqual(tree([1, 2, 3]).windows, [1, 2, 3], "windows in tree order")
}
