import CoreGraphics
import KosmonavtCore

func dropZoneChecks() {
    let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let t1 = CGRect(x: 0, y: 0, width: 500, height: 600), t2 = CGRect(x: 500, y: 0, width: 500, height: 600)
    let tiles: [WindowKey: CGRect] = [1: t1, 2: t2]
    func at(_ x: CGFloat, _ y: CGFloat, dragged: WindowKey = 3, isFree: Bool = false, _ ts: [WindowKey: CGRect] = tiles) -> DropTarget {
        dropTarget(at: CGPoint(x: x, y: y), area: area, tiles: ts, dragged: dragged, isFree: isFree)
    }
    checkEqual(at(750, 300), .swap(2), "middle of a tile: swap")
    checkEqual(at(520, 300), .split(2, .left), "left band of a tile: split left")
    checkEqual(at(750, 560), .split(2, .bottom), "bottom band of a tile: split bottom")
    checkEqual(at(990, 300), .screenEdge(.right), "near the screen edge: that whole side")
    // The top side needs the pointer pushed into the menu bar: a title bar is always near the top edge.
    checkEqual(at(500, -4), .screenEdge(.top), "pointer in the menu bar: top side")
    checkEqual(at(750, 20), .split(2, .top), "a title bar's height below the top: not the screen side")
    checkEqual(at(250, 20, dragged: 1), .stay, "nudged by its title bar: stays")
    checkEqual(at(500, 300, [:]), .fill, "empty screen: fill")
    checkEqual(at(500, 300, [3: t1]), .fill, "only the dragged window: fill")
    checkEqual(at(750, 300, isFree: true), .free, "Free screen: free")
    // Dropped back on its own spot: it stays (a small accidental drag changes nothing), never swaps with itself.
    checkEqual(at(250, 300, dragged: 1), .stay, "own tile: stay")
    checkEqual(at(750, 300, dragged: 1), .swap(2), "dragging 1 over 2: swap with 2")
    // A point in a gap goes to the nearest tile.
    let gapped: [WindowKey: CGRect] = [1: CGRect(x: 8, y: 8, width: 488, height: 584), 2: CGRect(x: 504, y: 8, width: 488, height: 584)]
    checkEqual(at(499, 300, gapped), .split(1, .right), "gap: nearest tile's near side")

    var tree = LayoutTree()
    tree.insert(1, splitting: nil, side: nil, area: area)
    tree.insert(2, splitting: 1, side: .right, area: area)
    checkEqual(previewFrame(for: .split(2, .left), tree: tree, dragged: 3, area: area, gap: 0),
               CGRect(x: 500, y: 0, width: 250, height: 600), "preview of split left")
    checkEqual(previewFrame(for: .free, tree: tree, dragged: 3, area: area, gap: 0), nil, "no preview when free")
    checkEqual(previewFrame(for: .swap(2), tree: tree, dragged: 1, area: area, gap: 0), t2, "preview of a swap")
    checkEqual(previewFrame(for: .swap(2), tree: tree, dragged: 3, area: area, gap: 0), t2,
               "preview of a swap across screens: the whole tile, as the drop gives it")
    checkEqual(previewFrame(for: .stay, tree: tree, dragged: 1, area: area, gap: 0), t1, "preview of stay: its own tile")
    checkEqual(previewFrame(for: .screenEdge(.left), tree: tree, dragged: 3, area: area, gap: 0),
               CGRect(x: 0, y: 0, width: 500, height: 600), "preview of the left screen side")

    var moved = tree
    apply(.split(2, .left), to: &moved, dragged: 1, area: area)
    checkEqual(Set(moved.windows), [1, 2], "split by a window of this tree: no duplicate")
    checkEqual(moved.frames(in: area, gap: 0)[1], CGRect(x: 0, y: 0, width: 500, height: 600), "1 removed, then splits 2 (2 alone fills first)")
    var filled = LayoutTree()
    apply(.fill, to: &filled, dragged: 3, area: area)
    checkEqual(filled.windows, [3], "fill an empty tree")
    var freed = tree
    apply(.free, to: &freed, dragged: 1, area: area)
    checkEqual(freed.windows, [2], "free: taken out")

    // The target window (9) closed between the last look at the pointer and the release.
    for t: DropTarget in [.swap(9), .split(9, .left)] {
        for dragged: WindowKey in [1, 3] {   // of this tree, and from another one
            var late = tree
            check(!apply(t, to: &late, dragged: dragged, area: area), "\(t) by \(dragged), target gone: fails")
            checkEqual(late, tree, "\(t) by \(dragged), target gone: tree unchanged")
        }
    }
}
