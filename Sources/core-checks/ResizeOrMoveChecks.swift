import CoreGraphics
import KosmonavtCore

/// A dragged window changed size: is the user resizing it, or did macOS fit it to the screen it was moved to?
func resizeOrMoveChecks() {
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
    let start = r(-840, 38, 836, 1067)
    check(!Geometry.isResize(from: start, to: r(780, 230, 836, 1049)), "resize or move: shrunk to fit another screen")
    check(!Geometry.isResize(from: start, to: r(780, 38, 836, 1049)), "resize or move: the same, moved straight sideways")
    check(!Geometry.isResize(from: start, to: r(-840, -1200, 836, 1049)), "resize or move: to a screen above")
    check(Geometry.isResize(from: start, to: r(-840, 38, 700, 1067)), "resize or move: right edge")
    check(Geometry.isResize(from: start, to: r(-900, 38, 896, 1067)), "resize or move: left edge")
    check(Geometry.isResize(from: start, to: r(-900, 138, 896, 967)), "resize or move: top left corner")
    check(Geometry.isResize(from: start, to: r(-890, 88, 936, 967)), "resize or move: ⌥, around the middle")
    check(Geometry.isResize(from: start, to: start), "resize or move: the first step, already in the starting frame")
}
