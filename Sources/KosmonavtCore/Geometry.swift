import CoreGraphics

public enum Geometry {
    /// `r` moved (not resized) so it lies inside `area` as far as it fits; a too-big side is pinned to the
    /// area's left or top edge. For a window that refused its tile's size: it keeps its size, on its screen.
    public static func shiftedInside(_ r: CGRect, _ area: CGRect) -> CGRect {
        let x = max(area.minX, min(r.minX, area.maxX - r.width))
        let y = max(area.minY, min(r.minY, area.maxY - r.height))
        return CGRect(x: x, y: y, width: r.width, height: r.height)
    }
}
