import AppKit

/// The menu bar icon: the app icon's helmet in a few lines (shell, visor facing left with a tiled layout in it,
/// ear disc, collar, star). A template image, so macOS tints it for light and dark menu bars.
enum MenuBarIcon {
    static func make() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let line: CGFloat = 1.25

            // Shell: the dome, open at the bottom where the collar sits.
            let shell = NSBezierPath()
            shell.appendArc(withCenter: NSPoint(x: 9.2, y: 8.6), radius: 7.0, startAngle: 145, endAngle: 40, clockwise: false)
            shell.lineWidth = line
            shell.lineCapStyle = .round
            shell.stroke()

            // Collar: a ring under the helmet.
            let collar = NSBezierPath(roundedRect: NSRect(x: 3.6, y: 13.6, width: 11.6, height: 3.0), xRadius: 1.5, yRadius: 1.5)
            collar.lineWidth = line
            collar.stroke()

            // Visor, facing left, with the tiled layout Kosmonavt makes: one tall window, two stacked.
            let visor = NSRect(x: 2.2, y: 6.0, width: 9.4, height: 6.4)
            let v = NSBezierPath(roundedRect: visor, xRadius: 2.0, yRadius: 2.0)
            v.lineWidth = line
            v.stroke()
            let tiles = NSBezierPath()
            tiles.move(to: NSPoint(x: 6.6, y: visor.minY)); tiles.line(to: NSPoint(x: 6.6, y: visor.maxY))
            tiles.move(to: NSPoint(x: 6.6, y: visor.midY)); tiles.line(to: NSPoint(x: visor.maxX, y: visor.midY))
            tiles.lineWidth = 0.9
            tiles.lineCapStyle = .round
            tiles.stroke()

            // Ear disc on the right side.
            let ear = NSBezierPath(ovalIn: NSRect(x: 13.4, y: 7.4, width: 3.2, height: 3.6))
            ear.lineWidth = line
            ear.stroke()

            // Star on the forehead.
            star(center: NSPoint(x: 7.4, y: 3.6), radius: 1.55).fill()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Kosmonavt"
        return img
    }

    private static func star(center c: NSPoint, radius r: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        for i in 0..<10 {
            let rr = i.isMultiple(of: 2) ? r : r * 0.45
            let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let pt = NSPoint(x: c.x + rr * cos(a), y: c.y + rr * sin(a))
            if i == 0 { p.move(to: pt) } else { p.line(to: pt) }
        }
        p.close()
        return p
    }
}
