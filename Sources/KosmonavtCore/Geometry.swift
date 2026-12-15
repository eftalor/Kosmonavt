import CoreGraphics

public enum Geometry {
    /// `r` moved (not resized) so it lies inside `area` as far as it fits; a too-big side is pinned to the
    /// Whether two frames overlap by at least half the larger one's area (nearly the same rectangle): an Open or
    /// Save panel's two windows.
    public static func mostlyOverlap(_ a: CGRect, _ b: CGRect) -> Bool {
        let i = a.intersection(b)
        guard !i.isNull, a.width * a.height > 0, b.width * b.height > 0 else { return false }
        return i.width * i.height * 2 >= max(a.width * a.height, b.width * b.height)
    }

    /// area's left or top edge. For a window that refused its tile's size: it keeps its size, on its screen.
    public static func shiftedInside(_ r: CGRect, _ area: CGRect) -> CGRect {
        let x = max(area.minX, min(r.minX, area.maxX - r.width))
        let y = max(area.minY, min(r.minY, area.maxY - r.height))
        return CGRect(x: x, y: y, width: r.width, height: r.height)
    }
}
