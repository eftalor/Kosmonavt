import CoreGraphics

public typealias WindowKey = UInt32            // CGWindowID
public enum Side: Sendable { case left, right, top, bottom }

/// One screen-and-Space's tiling: a binary tree of splits. Coordinates are top-left origin (AX style).
public struct LayoutTree: Sendable, Equatable {
    indirect enum Node: Sendable, Equatable {
        case leaf(WindowKey)
        case split(horizontal: Bool, ratio: CGFloat, Node, Node)   // horizontal: side by side
    }

    static let minRatio: CGFloat = 0.15
    static let maxRatio: CGFloat = 0.85

    var root: Node?

    public init() {}

    public var windows: [WindowKey] {
        var out: [WindowKey] = []
        func walk(_ n: Node) {
            switch n {
            case .leaf(let w): out.append(w)
            case .split(_, _, let a, let b): walk(a); walk(b)
            }
        }
        if let root { walk(root) }
        return out
    }

    public var isEmpty: Bool { root == nil }

    /// Splits `target` (or, when it's missing, the largest tile) to add `w`. False, and the tree unchanged, when
    /// there's no room: the area can't fit the tiles it has, or wouldn't after the split (`frames` is empty). With no
    /// `side` asked for, a `target` too small to split gives way to the largest tile.
    @discardableResult
    public mutating func insert(_ w: WindowKey, splitting target: WindowKey?, side: Side?, area: CGRect, gap: CGFloat = 0) -> Bool {
        guard let r = root else { root = .leaf(w); return true }
        let all = frames(in: area, gap: 0)
        guard let t = target.flatMap({ all[$0] != nil ? $0 : nil }) ?? largest(in: area), let f = all[t] else { return false }
        let s = side ?? (f.width >= f.height ? .right : .bottom)
        if setRoot(Self.replace(r, leaf: t, with: Self.pair(.leaf(w), .leaf(t), newSide: s)), ifFits: area, gap: gap) { return true }
        guard side == nil, let big = largest(in: area), big != t else { return false }
        return insert(w, splitting: big, side: nil, area: area, gap: gap)
    }

    /// Gives `w` that whole side of the area. False, and the tree unchanged, when the tiles wouldn't fit.
    @discardableResult
    public mutating func insertAtScreenEdge(_ w: WindowKey, side: Side, area: CGRect, gap: CGFloat = 0) -> Bool {
        guard let r = root else { root = .leaf(w); return true }
        return setRoot(Self.pair(.leaf(w), r, newSide: side), ifFits: area, gap: gap)
    }

    /// Takes `new` only if every tile gets a usable frame.
    private mutating func setRoot(_ new: Node, ifFits area: CGRect, gap: CGFloat) -> Bool {
        var copy = self
        copy.root = new
        guard !copy.frames(in: area, gap: gap).isEmpty else { return false }
        self = copy
        return true
    }

    public mutating func remove(_ w: WindowKey) {
        func rm(_ n: Node) -> Node? {
            switch n {
            case .leaf(let x): return x == w ? nil : n
            case .split(let h, let r, let a, let b):
                switch (rm(a), rm(b)) {
                case (nil, let b2): return b2
                case (let a2, nil): return a2
                case (let a2?, let b2?): return .split(horizontal: h, ratio: r, a2, b2)
                }
            }
        }
        if let r = root { root = rm(r) }
    }

    /// The two trade tiles. When only one is in the tree, the other takes its tile.
    public mutating func swap(_ a: WindowKey, _ b: WindowKey) {
        func sw(_ n: Node) -> Node {
            switch n {
            case .leaf(let x): return .leaf(x == a ? b : x == b ? a : x)
            case .split(let h, let r, let l, let rt): return .split(horizontal: h, ratio: r, sw(l), sw(rt))
            }
        }
        if let r = root { root = sw(r) }
    }

    /// `new` takes `old`'s tile, giving up its own if it has one; `old` leaves the tree. Nothing changes when `old`
    /// isn't in it.
    public mutating func takeTile(of old: WindowKey, by new: WindowKey) {
        guard old != new, windows.contains(old) else { return }
        remove(new)
        swap(old, new)
    }

    /// Every split in half. False, and the tree unchanged, when the tiles wouldn't fit.
    @discardableResult
    public mutating func resetRatios(area: CGRect, gap: CGFloat = 0) -> Bool {
        func reset(_ n: Node) -> Node {
            switch n {
            case .leaf: return n
            case .split(let h, _, let a, let b): return .split(horizontal: h, ratio: 0.5, reset(a), reset(b))
            }
        }
        guard let r = root else { return true }
        return setRoot(reset(r), ifFits: area, gap: gap)
    }

    /// The split holding `w` turns the other way: side by side ↔ one above the other. Its ratio stays, and so
    /// does the order (first is left or top). False, and the tree unchanged, when `w` isn't in the tree or is alone,
    /// or when the tiles wouldn't fit.
    public mutating func flipSplit(of w: WindowKey, area: CGRect, gap: CGFloat = 0) -> Bool {
        func flip(_ n: Node) -> Node? {
            guard case .split(let h, let r, let a, let b) = n else { return nil }
            if a == .leaf(w) || b == .leaf(w) { return .split(horizontal: !h, ratio: r, a, b) }
            if let a2 = flip(a) { return .split(horizontal: h, ratio: r, a2, b) }
            if let b2 = flip(b) { return .split(horizontal: h, ratio: r, a, b2) }
            return nil
        }
        guard let r = root, let flipped = flip(r) else { return false }
        return setRoot(flipped, ifFits: area, gap: gap)
    }

    /// Moves the nearest ancestor divider on each edge of `w` that changed. The tree stays unchanged when the tiles
    /// wouldn't fit.
    public mutating func resize(_ w: WindowKey, to newFrame: CGRect, area: CGRect, gap: CGFloat) {
        guard let old = frames(in: area, gap: gap)[w], let chain = ancestors(of: w, area: area, gap: gap) else { return }
        let before = self
        defer { if frames(in: area, gap: gap).isEmpty { self = before } }
        let edges: [(horizontal: Bool, wInFirst: Bool, from: CGFloat, to: CGFloat)] = [
            (true, true, old.maxX, newFrame.maxX), (true, false, old.minX, newFrame.minX),
            (false, true, old.maxY, newFrame.maxY), (false, false, old.minY, newFrame.minY)]
        var moves: [(depth: Int, edge: CGFloat)] = []
        for e in edges where abs(e.to - e.from) > 0.5 {
            if let depth = chain.lastIndex(where: { $0.horizontal == e.horizontal && $0.wInFirst == e.wInFirst }) {
                moves.append((depth, e.to))
            }
        }
        // Outermost first, reading the rects again each time: moving a divider changes the splits inside it.
        for m in moves.sorted(by: { $0.depth < $1.depth }) {
            guard let a = ancestors(of: w, area: area, gap: gap)?[m.depth] else { return }
            let start = a.horizontal ? a.rect.minX : a.rect.minY
            let span = (a.horizontal ? a.rect.width : a.rect.height) - gap
            guard span > 0 else { continue }
            let firstSize = a.wInFirst ? m.edge - start : m.edge - gap - start
            let ratio = min(Self.maxRatio, max(Self.minRatio, firstSize / span))
            root = Self.setRatio(root!, path: a.path, ratio)
        }
    }

    /// A window that keeps a size bigger than its tile (an app's minimum size): its tile grows to that size,
    /// within the area, and its neighbours shrink. It grows away from the area's edge it touches (right when it
    /// can, left from the right edge; down, or up from the bottom). False when the tree doesn't change: it fits,
    /// the dividers already give it all they can, or a neighbour would get too small to apply.
    public mutating func makeRoom(for w: WindowKey, size: CGSize, area: CGRect, gap: CGFloat) -> Bool {
        guard let tile = frames(in: area, gap: gap)[w] else { return false }
        let inner = area.insetBy(dx: gap, dy: gap)
        var f = tile
        if size.width > tile.width + 1 {
            f.size.width = min(size.width, inner.width)
            f.origin.x = tile.maxX >= inner.maxX - 1 ? tile.maxX - f.width : tile.minX
        }
        if size.height > tile.height + 1 {
            f.size.height = min(size.height, inner.height)
            f.origin.y = tile.maxY >= inner.maxY - 1 ? tile.maxY - f.height : tile.minY
        }
        guard f != tile else { return false }
        let before = self
        resize(w, to: f, area: area, gap: gap)
        return self != before
    }

    /// The smallest tile worth applying. An area that can't give every tile this much gets no frames at all
    /// (windows stay where they are) rather than slivers, or the infinite frames of an empty area.
    public static let minTile: CGFloat = 40

    /// `frames(in:gap:)` with `zoomed` (if it's in the tree) filling the whole area inside the gap, as if alone;
    /// the others keep their tiles, behind it.
    public func frames(in area: CGRect, gap: CGFloat, zoomed: WindowKey?) -> [WindowKey: CGRect] {
        var out = frames(in: area, gap: gap)
        if let zoomed, out[zoomed] != nil {
            var alone = LayoutTree()
            alone.insert(zoomed, splitting: nil, side: nil, area: area)
            out[zoomed] = alone.frames(in: area, gap: gap)[zoomed]
        }
        return out
    }

    public func frames(in area: CGRect, gap: CGFloat) -> [WindowKey: CGRect] {
        let inner = area.insetBy(dx: gap, dy: gap)
        guard !inner.isNull, inner.width >= Self.minTile, inner.height >= Self.minTile else { return [:] }
        var out: [WindowKey: CGRect] = [:]
        var tooSmall = false
        layout(gap: gap, area: area) { node, rect, _ in
            guard case .leaf(let w) = node else { return }
            if rect.width < Self.minTile || rect.height < Self.minTile { tooSmall = true }
            out[w] = rect.integral
        }
        return tooSmall ? [:] : out
    }

    /// The window with the biggest tile; on a tie, the last in tree order (new windows spiral inward).
    public func largest(in area: CGRect) -> WindowKey? {
        let all = frames(in: area, gap: 0)
        var best: (WindowKey, CGFloat)?
        for w in windows {
            guard let f = all[w] else { continue }
            let size = f.width * f.height
            // Within 1% counts as equal: odd sizes round one half a point bigger.
            if best == nil || size >= best!.1 * 0.99 { best = (w, max(size, best?.1 ?? 0)) }
        }
        return best?.0
    }

    /// The nearest tile on `side` that overlaps `w` along the other axis; on a tie, the first in tree order.
    public func neighbor(of w: WindowKey, toward side: Side, area: CGRect) -> WindowKey? {
        let all = frames(in: area, gap: 0)
        guard let f = all[w] else { return nil }
        var best: (WindowKey, CGFloat)?
        for c in windows where c != w {
            guard let g = all[c] else { continue }
            let dist: CGFloat
            switch side {
            case .left:   guard g.maxX <= f.minX + 1, g.minY < f.maxY, g.maxY > f.minY else { continue }; dist = f.minX - g.maxX
            case .right:  guard g.minX >= f.maxX - 1, g.minY < f.maxY, g.maxY > f.minY else { continue }; dist = g.minX - f.maxX
            case .top:    guard g.maxY <= f.minY + 1, g.minX < f.maxX, g.maxX > f.minX else { continue }; dist = f.minY - g.maxY
            case .bottom: guard g.minY >= f.maxY - 1, g.minX < f.maxX, g.maxX > f.minX else { continue }; dist = g.minY - f.maxY
            }
            if best == nil || dist < best!.1 { best = (c, dist) }
        }
        return best?.0
    }

    // MARK: - Internals

    /// Visits every node with its rect (gap already applied) and its path (false = first child).
    private func layout(gap: CGFloat, area: CGRect, _ visit: (Node, CGRect, [Bool]) -> Void) {
        func walk(_ n: Node, _ r: CGRect, _ path: [Bool]) {
            visit(n, r, path)
            guard case .split(let h, let ratio, let a, let b) = n else { return }
            if h {
                let first = ((r.width - gap) * ratio).rounded()
                walk(a, CGRect(x: r.minX, y: r.minY, width: first, height: r.height), path + [false])
                walk(b, CGRect(x: r.minX + first + gap, y: r.minY, width: r.width - first - gap, height: r.height), path + [true])
            } else {
                let first = ((r.height - gap) * ratio).rounded()
                walk(a, CGRect(x: r.minX, y: r.minY, width: r.width, height: first), path + [false])
                walk(b, CGRect(x: r.minX, y: r.minY + first + gap, width: r.width, height: r.height - first - gap), path + [true])
            }
        }
        if let root { walk(root, area.insetBy(dx: gap, dy: gap), []) }
    }

    private struct Ancestor { let path: [Bool]; let horizontal: Bool; let rect: CGRect; let wInFirst: Bool }

    /// The splits above `w`, root first.
    private func ancestors(of w: WindowKey, area: CGRect, gap: CGFloat) -> [Ancestor]? {
        var splits: [[Bool]: (Bool, CGRect)] = [:]
        var leafPath: [Bool]?
        layout(gap: gap, area: area) { node, rect, path in
            switch node {
            case .leaf(let x): if x == w { leafPath = path }
            case .split(let h, _, _, _): splits[path] = (h, rect)
            }
        }
        guard let lp = leafPath else { return nil }
        return (0..<lp.count).compactMap { depth in
            let p = Array(lp.prefix(depth))
            guard let (h, rect) = splits[p] else { return nil }
            return Ancestor(path: p, horizontal: h, rect: rect, wInFirst: !lp[depth])
        }
    }

    private static func pair(_ new: Node, _ old: Node, newSide: Side) -> Node {
        switch newSide {
        case .left:   return .split(horizontal: true, ratio: 0.5, new, old)
        case .right:  return .split(horizontal: true, ratio: 0.5, old, new)
        case .top:    return .split(horizontal: false, ratio: 0.5, new, old)
        case .bottom: return .split(horizontal: false, ratio: 0.5, old, new)
        }
    }

    private static func replace(_ n: Node, leaf t: WindowKey, with new: Node) -> Node {
        switch n {
        case .leaf(let x): return x == t ? new : n
        case .split(let h, let r, let a, let b): return .split(horizontal: h, ratio: r, replace(a, leaf: t, with: new), replace(b, leaf: t, with: new))
        }
    }

    private static func setRatio(_ n: Node, path: [Bool], _ ratio: CGFloat) -> Node {
        guard case .split(let h, let r, let a, let b) = n else { return n }
        guard let step = path.first else { return .split(horizontal: h, ratio: ratio, a, b) }
        let rest = Array(path.dropFirst())
        return step ? .split(horizontal: h, ratio: r, a, setRatio(b, path: rest, ratio))
                    : .split(horizontal: h, ratio: r, setRatio(a, path: rest, ratio), b)
    }
}
