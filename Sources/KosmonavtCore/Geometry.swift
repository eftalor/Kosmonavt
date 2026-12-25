import CoreGraphics

public enum Geometry {
    /// `r` moved (not resized) so it lies inside `area` as far as it fits; a too-big side is pinned to the
    /// area's left or top edge. For a window that refused its tile's size: it keeps its size, on its screen.
    public static func shiftedInside(_ r: CGRect, _ area: CGRect) -> CGRect {
        let x = max(area.minX, min(r.minX, area.maxX - r.width))
        let y = max(area.minY, min(r.minY, area.maxY - r.height))
        return CGRect(x: x, y: y, width: r.width, height: r.height)
    }

    /// Whether a window dragged from `start` to `now` is being resized by the user: along each axis an edge stays put
    /// (or the middle, with ⌥). macOS also shrinks a window moved to a smaller screen, but then everything moves.
    public static func isResize(from start: CGRect, to now: CGRect) -> Bool {
        func holds(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= 1 }
        return (holds(start.minX, now.minX) || holds(start.maxX, now.maxX) || holds(start.midX, now.midX))
            && (holds(start.minY, now.minY) || holds(start.maxY, now.maxY) || holds(start.midY, now.midY))
    }

    /// `size` in the middle of `area`, made smaller if need be to stay `margin` away from its edges.
    public static func centred(_ size: CGSize, in area: CGRect, margin: CGFloat) -> CGRect {
        let w = min(size.width, area.width - 2 * margin), h = min(size.height, area.height - 2 * margin)
        return CGRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h).integral
    }
}
