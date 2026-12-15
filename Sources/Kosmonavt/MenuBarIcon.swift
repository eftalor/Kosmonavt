import AppKit

/// The menu bar icon: two lines traced from the helmet artwork (`art/helmet.png`, 1024 px, top-left origin):
/// the helmet's outer edge and the visor's edge. A template image, so macOS tints it for light and dark menu bars.
enum MenuBarIcon {
    static func make() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let line: CGFloat = 1.25
            let xs = shell.map(\.0), ys = shell.map(\.1)
            let minX = xs.min()!, minY = ys.min()!, w = xs.max()! - minX, h = ys.max()! - minY
            let inset = line * 0.7
            let scale = min((18 - 2 * inset) / w, (18 - 2 * inset) / h)
            let ox = 9 - (minX + w / 2) * scale, oy = 9 - (minY + h / 2) * scale
            let path = NSBezierPath()
            for shape in [shell, visor] {
                for (i, p) in shape.enumerated() {
                    let pt = NSPoint(x: ox + p.0 * scale, y: oy + p.1 * scale)
                    if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
                }
                path.close()
            }
            path.lineWidth = line
            path.lineJoinStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Kosmonavt"
        return img
    }

    private static let shell: [(CGFloat, CGFloat)] = [
        (508, 178), (540, 179), (585, 186), (618, 195), (644, 206), (672, 222), (683, 235), (713, 259), (739, 288),
        (770, 338), (788, 390), (796, 444), (794, 490), (797, 513), (795, 547), (788, 575), (780, 591), (769, 608),
        (754, 624), (747, 641), (755, 657), (758, 671), (757, 714), (740, 741), (725, 756), (701, 775), (670, 793),
        (632, 811), (598, 823), (548, 835), (496, 843), (461, 845), (429, 844), (385, 838), (341, 826), (301, 806),
        (275, 784), (265, 771), (258, 757), (256, 740), (256, 707), (262, 688), (241, 604), (243, 581), (247, 565),
        (241, 527), (241, 483), (247, 444), (257, 407), (249, 375), (264, 340), (286, 302), (310, 272), (342, 243),
        (369, 224), (423, 194), (460, 184)
    ]

    private static let visor: [(CGFloat, CGFloat)] = [
        (330, 366), (354, 369), (464, 389), (560, 435), (624, 484), (627, 489), (626, 495), (607, 595), (604, 604),
        (531, 650), (465, 686), (427, 667), (327, 644), (298, 645), (272, 599), (260, 565), (253, 524), (254, 476),
        (259, 447), (267, 416), (286, 383), (293, 377)
    ]
}
