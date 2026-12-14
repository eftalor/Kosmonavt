import CoreGraphics

/// Screen order and neighbours, in AX coordinates (top-left origin, y down).
public enum ScreenOrder {
    public typealias Screen = (id: String, frame: CGRect)

    /// Left to right by `minX`, then top to bottom by `minY`.
    public static func leftToRight(_ s: [Screen]) -> [String] {
        s.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }.map(\.id)
    }

    /// The nearest screen (by centre distance) whose centre lies on `side` of this one's centre.
    public static func next(from id: String, toward side: Side, in s: [Screen]) -> String? {
        guard let from = s.first(where: { $0.id == id }) else { return nil }
        let c = CGPoint(x: from.frame.midX, y: from.frame.midY)
        return s.filter { other in
            guard other.id != id else { return false }
            switch side {
            case .left: return other.frame.midX < c.x
            case .right: return other.frame.midX > c.x
            case .top: return other.frame.midY < c.y
            case .bottom: return other.frame.midY > c.y
            }
        }.min { hypot($0.frame.midX - c.x, $0.frame.midY - c.y) < hypot($1.frame.midX - c.x, $1.frame.midY - c.y) }?.id
    }
}
