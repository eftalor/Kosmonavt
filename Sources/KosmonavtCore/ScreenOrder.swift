import CoreGraphics

/// Screen order and neighbours, in AX coordinates (top-left origin, y down).
public enum ScreenOrder {
    public typealias Screen = (id: String, frame: CGRect)

    /// Left to right by `minX`, then top to bottom by `minY`.
    public static func leftToRight(_ s: [Screen]) -> [String] {
        s.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }.map(\.id)
    }

    /// Every screen whose centre lies on `side` of this one's centre, nearest (by centre distance) first.
    public static func inDirection(from id: String, toward side: Side, in s: [Screen]) -> [String] {
        guard let from = s.first(where: { $0.id == id }) else { return [] }
        let c = CGPoint(x: from.frame.midX, y: from.frame.midY)
        func dist(_ r: CGRect) -> CGFloat { hypot(r.midX - c.x, r.midY - c.y) }
        return s.filter { other in
            guard other.id != id else { return false }
            switch side {
            case .left: return other.frame.midX < c.x
            case .right: return other.frame.midX > c.x
            case .top: return other.frame.midY < c.y
            case .bottom: return other.frame.midY > c.y
            }
        }.sorted { dist($0.frame) < dist($1.frame) }.map(\.id)
    }

    /// The nearest screen whose centre lies on `side` of this one's centre.
    public static func next(from id: String, toward side: Side, in s: [Screen]) -> String? {
        inDirection(from: id, toward: side, in: s).first
    }
}
