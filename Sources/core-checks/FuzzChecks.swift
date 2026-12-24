import CoreGraphics
import KosmonavtCore

/// SplitMix64: a small seeded generator, so a failing run can be repeated exactly.
private struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Random edits of a `LayoutTree` (insert, remove, swap, resize, make room, flip, even splits) on screens big and
/// too small, checking after each step that the tree still holds exactly the windows it should and that its tiles
/// stay inside the area without overlapping. Seeded: a failure names its seed and step.
func layoutTreeFuzzChecks() {
    let areas = [CGRect(x: 0, y: 25, width: 1512, height: 957), CGRect(x: -1920, y: 0, width: 1920, height: 1080),
                 CGRect(x: 0, y: 0, width: 300, height: 200), CGRect(x: 10, y: 10, width: 90, height: 60)]
    var problems: [String] = []
    var insertsFailed = 0, insertsDone = 0, roomsMade = 0, flips = 0
    for seed: UInt64 in 1...40 {
        var rng = SeededRandom(state: seed)
        var tree = LayoutTree()
        var model: Set<WindowKey> = []
        var next: WindowKey = 1
        let area = areas[Int(seed) % areas.count]
        let gap: CGFloat = [0, 8, 12][Int(seed) % 3]
        for step in 0..<200 {
            let at = "seed \(seed) step \(step)"
            let present = tree.windows
            let pick = present.randomElement(using: &rng)
            let fitted = !tree.frames(in: area, gap: gap).isEmpty
            switch Int.random(in: 0..<11, using: &rng) {
            case 0...3 where model.count < 12:
                let target: WindowKey? = Bool.random(using: &rng) ? pick : nil
                let side: Side? = Bool.random(using: &rng) ? [Side.left, .right, .top, .bottom].randomElement(using: &rng) : nil
                let before = tree
                if tree.insert(next, splitting: target, side: side, area: area, gap: gap) {
                    model.insert(next); insertsDone += 1
                    if model.count > 1, tree.frames(in: area, gap: gap).isEmpty { problems.append("\(at): an insert left no frames") }
                } else {
                    insertsFailed += 1
                    if tree != before { problems.append("\(at): a failed insert changed the tree") }
                }
                next += 1
            case 4, 5:
                guard let w = pick else { continue }
                tree.remove(w)
                model.remove(w)
            case 6:
                guard let a = pick, let b = present.randomElement(using: &rng) else { continue }
                let before = tree
                tree.swap(a, b)
                var back = tree
                back.swap(a, b)
                if back != before { problems.append("\(at): swapping \(a) and \(b) twice isn't a no-op") }
            case 7:
                guard let w = pick, let f = tree.frames(in: area, gap: gap)[w] else { continue }
                let d = { CGFloat(Int.random(in: -200...200, using: &rng)) }
                tree.resize(w, to: CGRect(x: f.minX + d(), y: f.minY + d(), width: f.width + d(), height: f.height + d()),
                            area: area, gap: gap)
            case 8:
                guard let w = pick else { continue }
                let before = tree
                let size = CGSize(width: CGFloat.random(in: 100...1400, using: &rng),
                                  height: CGFloat.random(in: 100...900, using: &rng))
                if tree.makeRoom(for: w, size: size, area: area, gap: gap) { roomsMade += 1 }
                else if tree != before { problems.append("\(at): makeRoom said no change but changed the tree") }
            case 9:
                let before = tree
                if !tree.resetRatios(area: area, gap: gap), tree != before { problems.append("\(at): refused even splits changed the tree") }
            default:
                guard let w = pick else { continue }
                let before = tree
                if tree.flipSplit(of: w, area: area, gap: gap) {
                    flips += 1
                    var back = tree
                    // Back to a layout that didn't fit is refused.
                    if back.flipSplit(of: w, area: area, gap: gap) ? back != before : fitted {
                        problems.append("\(at): flipping \(w) twice isn't a no-op")
                    }
                } else if tree != before {
                    problems.append("\(at): a refused flip changed the tree")
                }
            }
            if fitted, !model.isEmpty, tree.frames(in: area, gap: gap).isEmpty { problems.append("\(at): a layout that fitted no longer does") }
            problems += treeProblems(tree, model: model, area: area, gap: gap, at: at)
            if problems.count > 5 { break }
        }
        if problems.count > 5 { break }
    }
    check(problems.isEmpty, "fuzz: \(problems.prefix(5).joined(separator: "; "))")
    check(insertsDone > 0 && insertsFailed > 0, "fuzz: both inserts that fit and inserts with no room were tried")
    check(roomsMade > 0, "fuzz: makeRoom changed a tree at least once")
    check(flips > 0, "fuzz: a split was flipped at least once")
}

/// What's wrong with a tree: windows not as expected, or tiles outside the area or overlapping.
private func treeProblems(_ tree: LayoutTree, model: Set<WindowKey>, area: CGRect, gap: CGFloat, at: String) -> [String] {
    var out: [String] = []
    let windows = tree.windows
    if windows.count != Set(windows).count { out.append("\(at): a window is in the tree twice: \(windows)") }
    if Set(windows) != model { out.append("\(at): tree has \(windows.sorted()), expected \(model.sorted())") }
    if tree.isEmpty != model.isEmpty { out.append("\(at): isEmpty is \(tree.isEmpty) with \(model.count) windows") }
    let frames = tree.frames(in: area, gap: gap)
    guard !frames.isEmpty else { return out }   // no room for its tiles: allowed, windows stay where they are
    if Set(frames.keys) != model { out.append("\(at): frames for \(frames.keys.sorted()), windows \(model.sorted())") }
    let inner = area.insetBy(dx: gap, dy: gap).insetBy(dx: -1, dy: -1)
    let list = frames.sorted { $0.key < $1.key }
    for (i, (w, f)) in list.enumerated() {
        if !inner.contains(f) { out.append("\(at): \(w)'s tile \(f) is outside \(area) with gap \(gap)") }
        if f.width < LayoutTree.minTile || f.height < LayoutTree.minTile { out.append("\(at): \(w)'s tile \(f) is a sliver") }
        for (v, g) in list[(i + 1)...] {
            let o = f.intersection(g)
            if !o.isNull, o.width > 1, o.height > 1 { out.append("\(at): \(w) \(f) overlaps \(v) \(g)") }
        }
    }
    // Without a gap the tiles cover the whole area.
    if gap == 0 {
        let covered = frames.values.reduce(0) { $0 + $1.width * $1.height }
        if abs(covered - area.width * area.height) > 1 { out.append("\(at): tiles cover \(covered) of \(area.width * area.height)") }
    }
    return out
}
