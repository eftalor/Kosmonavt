import CoreGraphics
import KosmonavtCore

/// Cases the Phase 1 review found unchecked.
func reviewFixChecks() {
    // ⌃⌥←/→ only reaches screens beside this one, not above or below (built-in screen under an offset external).
    let builtIn = (id: "L", frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
    let above = (id: "E", frame: CGRect(x: -300, y: -1440, width: 2560, height: 1440))
    checkEqual(ScreenOrder.inDirection(from: "L", toward: .right, in: [builtIn, above]), [], "screen above isn't 'right'")
    checkEqual(ScreenOrder.inDirection(from: "L", toward: .left, in: [builtIn, above]), [], "screen above isn't 'left'")
    checkEqual(ScreenOrder.inDirection(from: "L", toward: .top, in: [builtIn, above]), ["E"], "screen above is 'top'")

    // Odd sizes: the spiral must not depend on a 1 pt rounding difference.
    let odd = CGRect(x: 0, y: 0, width: 1001, height: 601)
    var t = LayoutTree()
    for w: WindowKey in [1, 2, 3] { t.insert(w, splitting: nil, side: nil, area: odd) }
    checkEqual(t.frames(in: odd, gap: 0)[1]?.height, 601, "odd area: third window splits 2, not 1")

    // Degenerate areas give no frames rather than infinite or negative ones.
    var one = LayoutTree(); one.insert(1, splitting: nil, side: nil, area: .zero)
    checkEqual(one.frames(in: .zero, gap: 8), [:], "zero area: no frames")
    var two = LayoutTree()
    let tiny = CGRect(x: 0, y: 0, width: 20, height: 20)
    for w: WindowKey in [1, 2] { two.insert(w, splitting: nil, side: nil, area: tiny) }
    checkEqual(two.frames(in: tiny, gap: 8), [:], "area too small for its tiles: no frames")

    // A window that refuses its size is shifted back onto its screen.
    let usable = CGRect(x: 0, y: 30, width: 1920, height: 1050)
    checkEqual(Geometry.shiftedInside(CGRect(x: 1446, y: 38, width: 736, height: 500), usable),
               CGRect(x: 1184, y: 38, width: 736, height: 500), "refused size: shifted left to stay on screen")
    checkEqual(Geometry.shiftedInside(CGRect(x: 100, y: 900, width: 400, height: 400), usable),
               CGRect(x: 100, y: 680, width: 400, height: 400), "refused size: shifted up")
    checkEqual(Geometry.shiftedInside(CGRect(x: 500, y: 38, width: 3000, height: 500), usable).minX, 0,
               "wider than the screen: pinned to its left edge")
}

/// Open and Save panels: another process draws over the app's window. Overlap ≥ half the larger one = the same panel.
func filePanelChecks() {
    // Measured on the dev Mac: TextEdit's Open panel window and the panel service's window over it.
    let app = CGRect(x: 27, y: 44, width: 1866, height: 1014), service = CGRect(x: 8, y: 34, width: 1904, height: 1034)
    check(Geometry.mostlyOverlap(app, service), "file panel: the service window over the app's panel")
    check(!Geometry.mostlyOverlap(app, CGRect(x: 0, y: 580, width: 500, height: 500)), "file panel: a parked service window elsewhere")
    check(!Geometry.mostlyOverlap(CGRect(x: 0, y: 0, width: 800, height: 600), CGRect(x: 700, y: 0, width: 800, height: 600)), "file panel: a neighbour touching the edge")
    check(!Geometry.mostlyOverlap(.zero, .zero), "file panel: empty frames")
}

func filePanelWindowChecks() {
    // Measured on the dev Mac (macOS 27.3): the service's window over TextEdit's Open panel is listed as off screen,
    // next to 64x64 parked ones of the same service.
    let panel = CGRect(x: -2666, y: 528, width: 948, height: 513)
    let list: [FilePanel.ListedWindow] = [
        .init(pid: 21082, layer: 0, frame: panel),                                        // off screen, still the panel
        .init(pid: 21082, layer: 0, frame: CGRect(x: 0, y: 580, width: 64, height: 64)),   // parked
        .init(pid: 999, layer: 0, frame: CGRect(x: 0, y: 0, width: 800, height: 600)),      // another app
        .init(pid: 21082, layer: 3, frame: CGRect(x: 0, y: 0, width: 800, height: 600)),    // not a normal window
    ]
    checkEqual(FilePanel.frames(list, service: [837, 21082]), [panel], "file panel: the service's real windows, on screen or not")
    checkEqual(FilePanel.frames(list, service: []), [], "file panel: no service running")
}

func zoomChecks() {
    let area = CGRect(x: 0, y: 0, width: 1000, height: 800)
    var tree = LayoutTree()
    tree.insert(1, splitting: nil, side: nil, area: area)
    tree.insert(2, splitting: 1, side: .right, area: area)
    let plain = tree.frames(in: area, gap: 8)
    let zoomed = tree.frames(in: area, gap: 8, zoomed: 2)
    checkEqual(zoomed[2], CGRect(x: 8, y: 8, width: 984, height: 784), "zoom: the zoomed window fills the screen inside the gap")
    checkEqual(zoomed[1], plain[1], "zoom: the others keep their tiles")
    checkEqual(tree.frames(in: area, gap: 8, zoomed: 9), plain, "zoom: a window not in the tree changes nothing")
    checkEqual(tree.frames(in: area, gap: 8, zoomed: nil), plain, "zoom: none")
}
