import CoreGraphics
import KosmonavtCore

/// A window that keeps a size bigger than its tile (an app's minimum): the tile grows to it, the neighbours shrink.
func makeRoomChecks() {
    let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
    func tree(_ ws: [WindowKey]) -> LayoutTree {
        var t = LayoutTree()
        for w in ws { t.insert(w, splitting: nil, side: nil, area: area) }
        return t
    }

    // The case from the dev notes: a mail app top right, wider than its tile. It grows left (its tile is on the
    // area's right edge); the window below it shares the column, so it widens too.
    var wide = tree([1, 2, 3])
    check(wide.makeRoom(for: 2, size: CGSize(width: 700, height: 300), area: area, gap: 0), "make room: wider")
    checkEqual(wide.frames(in: area, gap: 0), [1: r(0, 0, 300, 600), 2: r(300, 0, 700, 300), 3: r(300, 300, 700, 300)],
               "make room: grows left from the right edge")

    var right = tree([1, 2])
    check(right.makeRoom(for: 1, size: CGSize(width: 700, height: 600), area: area, gap: 0), "make room: left tile")
    checkEqual(right.frames(in: area, gap: 0)[1], r(0, 0, 700, 600), "make room: grows right from the left edge")

    var tall = tree([1, 2, 3])
    check(tall.makeRoom(for: 2, size: CGSize(width: 500, height: 400), area: area, gap: 0), "make room: taller")
    checkEqual(tall.frames(in: area, gap: 0)[3], r(500, 400, 500, 200), "make room: the one below shrinks")

    var huge = tree([1, 2])
    check(huge.makeRoom(for: 1, size: CGSize(width: 2000, height: 600), area: area, gap: 0), "make room: too big")
    checkEqual(huge.frames(in: area, gap: 0)[1], r(0, 0, 850, 600), "make room: no more than the ratio allows")
    check(!huge.makeRoom(for: 1, size: CGSize(width: 2000, height: 600), area: area, gap: 0),
          "make room: nothing more to give, no change")

    var fits = tree([1, 2])
    check(!fits.makeRoom(for: 1, size: CGSize(width: 500, height: 600), area: area, gap: 0), "make room: fits")
    checkEqual(fits, tree([1, 2]), "make room: a fitting window changes nothing")
    var alone = tree([1])
    check(!alone.makeRoom(for: 1, size: CGSize(width: 2000, height: 2000), area: area, gap: 0), "make room: alone")
    var unknown = tree([1, 2])
    check(!unknown.makeRoom(for: 9, size: CGSize(width: 700, height: 600), area: area, gap: 0), "make room: unknown")

    var gapped = tree([1, 2])
    check(gapped.makeRoom(for: 1, size: CGSize(width: 600, height: 584), area: area, gap: 8), "make room: gap")
    checkEqual(gapped.frames(in: area, gap: 8)[1], r(8, 8, 600, 584), "make room: with gaps")
    checkEqual(gapped.frames(in: area, gap: 8)[2], r(616, 8, 376, 584), "make room: neighbour after the gap")
}
