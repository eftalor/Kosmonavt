// Renders the app icon from line art (dark lines on a light background) into an .iconset folder.
// Usage: swift scripts/make-icon.swift art/helmet.png <out>.iconset   (scripts/make-icon.sh runs it)
//
// Apple's macOS icon grid at 1024 px: an 824 × 824 rounded square with continuous corners (radius 185.4),
// 100 px margins, a soft shadow. On macOS 26+ an icon that isn't this shape gets boxed in a grey tile.
// The art's lines become the ink. Small sizes get thicker lines, or they fade to grey.
import AppKit
import CoreImage

let args = CommandLine.arguments
guard args.count == 3 else { print("usage: make-icon.swift <art.png> <out.iconset>"); exit(2) }
let outDir = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
guard let art = CIImage(contentsOf: URL(fileURLWithPath: args[1])) else { print("can't read \(args[1])"); exit(1) }
let ci = CIContext()
let gray = CGColorSpaceCreateDeviceGray()

/// White where the art has ink, black elsewhere (an 8-bit grey clip mask). `thicken`: extra line radius in px.
/// Levels first: the art has compression noise near white, which would show as grey specks (and grow when
/// thickened). Ink below about 25% drops out, above about 75% becomes solid; the edges stay smooth.
func inkMask(thicken radius: Double) -> CGImage {
    let (lo, hi): (CGFloat, CGFloat) = (0.25, 0.75)
    let a = 1 / (hi - lo), b = -lo / (hi - lo)
    var img = art.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        .applyingFilter("CIColorInvert")
        .applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0), "inputBiasVector": CIVector(x: b, y: b, z: b, w: 0)])
        .applyingFilter("CIColorClamp")
    if radius > 0 { img = img.applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: radius]) }
    return ci.createCGImage(img, from: art.extent, format: .L8, colorSpace: gray)!
}

/// The bounding box of the ink, in image pixels (origin top-left, as CGImage rows are stored).
func inkBounds(_ mask: CGImage) -> CGRect {
    let w = mask.width, h = mask.height
    var bytes = [UInt8](repeating: 0, count: w * h)
    let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: gray,
                        bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.draw(mask, in: CGRect(x: 0, y: 0, width: w, height: h))
    var minX = w, minY = h, maxX = 0, maxY = 0
    for y in 0..<h { for x in 0..<w where bytes[y * w + x] > 100 {
        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
    } }
    return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
}

/// Apple's continuous-curvature rounded rectangle (the icon shape; PaintCode's measurements of iOS 7+).
func continuousRoundedRect(_ r: CGRect, radius: CGFloat) -> CGPath {
    let p = CGMutablePath()
    // Each corner: its point, the direction back along the edge coming in, the direction along the edge going out.
    let corners: [(CGPoint, CGVector, CGVector)] = [
        (CGPoint(x: r.maxX, y: r.maxY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1)),
        (CGPoint(x: r.maxX, y: r.minY), CGVector(dx: 0, dy: 1), CGVector(dx: -1, dy: 0)),
        (CGPoint(x: r.minX, y: r.minY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)),
        (CGPoint(x: r.minX, y: r.maxY), CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0)),
    ]
    for (i, (c, a, b)) in corners.enumerated() {
        func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            CGPoint(x: c.x + (u * a.dx + v * b.dx) * radius, y: c.y + (u * a.dy + v * b.dy) * radius)
        }
        if i == 0 { p.move(to: pt(1.52866483, 0)) } else { p.addLine(to: pt(1.52866483, 0)) }
        p.addCurve(to: pt(0.63149399, 0.07491100), control1: pt(1.08849323, 0), control2: pt(0.86840689, 0))
        p.addCurve(to: pt(0.07491176, 0.63149399), control1: pt(0.37282392, 0.16905899), control2: pt(0.16906013, 0.37282401))
        p.addCurve(to: pt(0, 1.52866483), control1: pt(0, 0.86840701), control2: pt(0, 1.08849299))
    }
    p.closeSubpath()
    return p
}

let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let plate = continuousRoundedRect(plateRect, radius: 185.4)
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ink = CGColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 1)
let gradient = CGGradient(colorsSpace: srgb, colors: [CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
                                                      CGColor(srgbRed: 0.90, green: 0.92, blue: 0.95, alpha: 1)] as CFArray,
                          locations: [0, 1])!

// Where the art goes: its ink box, scaled to 78% of the plate, centred.
let box = inkBounds(inkMask(thicken: 0))
let fit = plateRect.width * 0.78 / max(box.width, box.height)
let artRect = CGRect(x: plateRect.midX - box.width * fit / 2, y: plateRect.midY - box.height * fit / 2,
                     width: box.width * fit, height: box.height * fit)

/// One icon size. `thicken` is in art pixels.
func render(size s: Int, thicken: Double) -> CGImage {
    let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(s) / 1024
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: k, y: k)
    // Shadow (its offset and blur aren't scaled by the transform, so scale them here).
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 22 * k, color: CGColor(gray: 0, alpha: 0.28))
    ctx.addPath(plate)
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()
    // Plate: a light gradient, then the ink through the mask, then a hairline edge.
    ctx.saveGState()
    ctx.addPath(plate)
    ctx.clip()
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: plateRect.maxY), end: CGPoint(x: 512, y: plateRect.minY), options: [])
    let pad = CGFloat(thicken) + 2
    let crop = box.insetBy(dx: -pad, dy: -pad)
    let mask = inkMask(thicken: thicken).cropping(to: crop)!
    ctx.clip(to: artRect.insetBy(dx: -pad * fit, dy: -pad * fit), mask: mask)
    ctx.setFillColor(ink)
    ctx.fill(plateRect)
    ctx.restoreGState()
    ctx.addPath(plate)
    ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.10))
    ctx.setLineWidth(max(1.5, 1 / k))
    ctx.strokePath()
    return ctx.makeImage()!
}

// Pixel size → extra line radius (in art pixels): lines stay visible small without merging into a blob.
let thickenFor: [Int: Double] = [1024: 0, 512: 0, 256: 1, 128: 2, 64: 5, 32: 9, 16: 9]
for (name, s) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                  ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    let rep = NSBitmapImageRep(cgImage: render(size: s, thicken: thickenFor[s] ?? 0))
    try! rep.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent("icon_\(name).png"))
}
print("wrote \(outDir.path)")
