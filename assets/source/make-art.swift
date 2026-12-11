// Draws Snapfeel's artwork: Community icon, Community cover and the macOS app icon set.
// Usage: swift assets/source/make-art.swift <out dir> "<product name>"
// Edit colors and the motif here, then run scripts/build-assets.sh.
import AppKit
let out = CommandLine.arguments[1]
let product = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Snapfeel"
func color(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
let bg = color(0x14161B), card = color(0xECEEF2), card2 = color(0xA9B0BC), accent = color(0xFF5A36), ripple = color(0xFF5A36, 0.55)

func render(_ w: Int, _ h: Int, _ name: String, _ draw: (CGContext) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1)   // top-left origin
    draw(c)
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/" + name))
}
func rrect(_ c: CGContext, _ r: CGRect, _ rad: CGFloat, _ col: NSColor) {
    c.setFillColor(col.cgColor); c.addPath(CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)); c.fillPath()
}
// Motif in a unit box (s = scale, o = origin): two shapes whose left edges align on a guide,
// with haptic ripples where the guide meets the moving shape.
func motif(_ c: CGContext, _ o: CGPoint, _ s: CGFloat) {
    let gx = o.x + 30 * s
    rrect(c, CGRect(x: gx, y: o.y + 18 * s, width: 58 * s, height: 26 * s), 5 * s, card2)
    rrect(c, CGRect(x: gx, y: o.y + 58 * s, width: 40 * s, height: 30 * s), 5 * s, card)
    c.setStrokeColor(accent.cgColor); c.setLineWidth(2.2 * s)
    c.setLineDash(phase: 0, lengths: [])
    c.move(to: CGPoint(x: gx, y: o.y + 8 * s)); c.addLine(to: CGPoint(x: gx, y: o.y + 98 * s)); c.strokePath()
    let p = CGPoint(x: gx, y: o.y + 73 * s)
    c.setFillColor(accent.cgColor); c.fillEllipse(in: CGRect(x: p.x - 4 * s, y: p.y - 4 * s, width: 8 * s, height: 8 * s))
    for (i, r) in [10.0, 16.0].enumerated() {
        c.setStrokeColor(ripple.withAlphaComponent(i == 0 ? 0.8 : 0.45).cgColor); c.setLineWidth(2 * s)
        c.addArc(center: p, radius: CGFloat(r) * s, startAngle: .pi * 0.62, endAngle: .pi * 1.38, clockwise: false); c.strokePath()
    }
}
render(128, 128, "icon-128.png") { c in
    rrect(c, CGRect(x: 0, y: 0, width: 128, height: 128), 28, bg)
    motif(c, CGPoint(x: 6, y: 11), 1.06)
}
render(1920, 1080, "cover-1920x1080.png") { c in
    c.setFillColor(bg.cgColor); c.fill(CGRect(x: 0, y: 0, width: 1920, height: 1080))
    motif(c, CGPoint(x: 1080, y: 190), 6.6)
    func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ col: NSColor, _ y: CGFloat) {
        let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: col]
        NSGraphicsContext.saveGraphicsState()
        c.saveGState(); c.translateBy(x: 0, y: 1080); c.scaleBy(x: 1, y: -1)
        NSAttributedString(string: s, attributes: a).draw(at: NSPoint(x: 150, y: 1080 - y))
        c.restoreGState(); NSGraphicsContext.restoreGraphicsState()
    }
    text(product, 150, .bold, card, 470)
    text("Feel your alignments.", 64, .medium, accent, 570)
    text("Haptic ticks on the Logitech MX Master 4", 40, .regular, card2, 660)
    text("while you design in Figma.", 40, .regular, card2, 715)
}

// macOS app icon: Big Sur grid (body 824/1024 with transparent margin), all iconset sizes.
let iconset = out + "/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for (pt, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    let px = pt * scale
    let name = "AppIcon.iconset/icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
    render(px, px, name) { c in
        let k = CGFloat(px) / 1024
        let body = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
        rrect(c, body, 185 * k, bg)
        motif(c, CGPoint(x: body.minX + 40 * k, y: body.minY + 70 * k), 6.8 * k)
    }
}
