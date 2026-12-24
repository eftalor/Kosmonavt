import CoreGraphics

/// Where a dragged window lands (spec › Mouse). `.stay`: dropped back on its own tile, nothing changes.
public enum DropTarget: Sendable, Equatable { case swap(WindowKey), split(WindowKey, Side), screenEdge(Side), fill, free, stay }

/// The drop target for pointer `p` on a screen whose usable area is `area`. `tiles` are the frames on screen now
/// (they don't move during a drag), possibly including the dragged window's own.
public func dropTarget(at p: CGPoint, area: CGRect, tiles: [WindowKey: CGRect], dragged: WindowKey,
                       isFree: Bool, edgeBand: CGFloat = 40) -> DropTarget {
    if isFree { return .free }
    let others = tiles.filter { $0.key != dragged }
    if others.isEmpty { return .fill }
    // The top side needs the pointer pushed into the menu bar (or against it): a window is held by its title bar,
    // which is always within the band of the top edge.
    if p.y <= area.minY + 2 { return .screenEdge(.top) }
    let edges: [(Side, CGFloat)] = [(.left, p.x - area.minX), (.right, area.maxX - p.x), (.bottom, area.maxY - p.y)]
    if let near = edges.filter({ $0.1 < edgeBand }).min(by: { $0.1 < $1.1 }) { return .screenEdge(near.0) }
    if let own = tiles[dragged], own.contains(p) { return .stay }
    // Inside a tile, or else the nearest tile, judged at the nearest point of it.
    let (key, rect) = others.min { distance(p, $0.value) < distance(p, $1.value) || 
        (distance(p, $0.value) == distance(p, $1.value) && $0.key < $1.key) }!
    let q = CGPoint(x: min(max(p.x, rect.minX), rect.maxX), y: min(max(p.y, rect.minY), rect.maxY))
    let centre = rect.insetBy(dx: rect.width * 0.3, dy: rect.height * 0.3)
    if centre.contains(q) { return .swap(key) }
    let rel: [(Side, CGFloat)] = [(.left, (q.x - rect.minX) / rect.width), (.right, (rect.maxX - q.x) / rect.width),
                                  (.top, (q.y - rect.minY) / rect.height), (.bottom, (rect.maxY - q.y) / rect.height)]
    return .split(key, rel.min { $0.1 < $1.1 }!.0)
}

private func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
    hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY))
}

/// The frame the dragged window would get: `apply` on a copy (nil when it floats). A swap with a window of another
/// screen's tree trades tiles, so it gets that window's whole tile.
public func previewFrame(for t: DropTarget, tree: LayoutTree, dragged: WindowKey, area: CGRect, gap: CGFloat) -> CGRect? {
    if t == .free { return nil }
    if case .swap(let other) = t, !tree.windows.contains(dragged) { return tree.frames(in: area, gap: gap)[other] }
    var copy = tree
    apply(t, to: &copy, dragged: dragged, area: area, gap: gap)
    return copy.frames(in: area, gap: gap)[dragged]
}

/// Puts the dragged window where the target says. A window from another tree is simply added; for `.swap` it
/// then splits the target (a swap across screens is the caller's: it knows both trees). False, and the tree
/// unchanged, when the dragged window can't be added (no room: see `LayoutTree.insert`) or the target
/// window is no longer in the tree (it closed just before the release).
@discardableResult
public func apply(_ t: DropTarget, to tree: inout LayoutTree, dragged: WindowKey, area: CGRect, gap: CGFloat = 0) -> Bool {
    switch t {
    case .swap(let other), .split(let other, _): guard tree.windows.contains(other) else { return false }
    case .screenEdge, .fill, .free, .stay: break
    }
    var copy = tree
    let mine = copy.windows.contains(dragged)
    var ok = true
    switch t {
    case .stay: if !mine { ok = copy.insert(dragged, splitting: nil, side: nil, area: area, gap: gap) }
    case .swap(let other):
        if mine { copy.swap(dragged, other) } else { ok = copy.insert(dragged, splitting: other, side: nil, area: area, gap: gap) }
    case .split(let other, let side):
        copy.remove(dragged)
        ok = copy.insert(dragged, splitting: other, side: side, area: area, gap: gap)
    case .screenEdge(let side):
        copy.remove(dragged)
        ok = copy.insertAtScreenEdge(dragged, side: side, area: area, gap: gap)
    case .fill:
        copy.remove(dragged)
        ok = copy.insert(dragged, splitting: nil, side: nil, area: area, gap: gap)
    case .free:
        copy.remove(dragged)
    }
    if ok { tree = copy }
    return ok
}
