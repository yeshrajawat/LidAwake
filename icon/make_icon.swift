// Draws the LidAwake app icon and writes icon/AppIcon.icns.
// Run: swift icon/make_icon.swift   (from the repo root)
import AppKit

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(px) / 1024.0
    ctx.scaleBy(x: s, y: s)

    // Background tile (macOS icon grid: 824pt tile, centred, with drop shadow).
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor(red: 0.10, green: 0.11, blue: 0.24, alpha: 1).setFill()
    tilePath.fill()
    ctx.restoreGState()
    ctx.saveGState()
    tilePath.addClip()
    NSGradient(colors: [NSColor(red: 0.30, green: 0.27, blue: 0.62, alpha: 1),   // top: indigo
                        NSColor(red: 0.08, green: 0.09, blue: 0.22, alpha: 1)])!  // bottom: night navy
        .draw(in: tile, angle: -90)
    // Soft warm glow behind the cup.
    NSGradient(colors: [NSColor(red: 1.0, green: 0.70, blue: 0.30, alpha: 0.45), .clear])!
        .draw(fromCenter: NSPoint(x: 512, y: 440), radius: 0, toCenter: NSPoint(x: 512, y: 440), radius: 380, options: [])
    // A few stars.
    NSColor.white.withAlphaComponent(0.8).setFill()
    for (x, y, r) in [(250.0, 790.0, 7.0), (760.0, 820.0, 5.0), (800.0, 660.0, 8.0), (220.0, 600.0, 4.5), (680.0, 760.0, 3.5)] {
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)).fill()
    }
    ctx.restoreGState()

    let cream = NSColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1)
    let amber = NSColor(red: 1.0, green: 0.71, blue: 0.28, alpha: 1)

    // Saucer.
    cream.setFill()
    NSBezierPath(roundedRect: NSRect(x: 262, y: 262, width: 500, height: 46), xRadius: 23, yRadius: 23).fill()

    // Cup body: flat top, rounded bottom.
    let cup = NSBezierPath()
    cup.move(to: NSPoint(x: 302, y: 600))
    cup.line(to: NSPoint(x: 662, y: 600))
    cup.curve(to: NSPoint(x: 560, y: 300), controlPoint1: NSPoint(x: 662, y: 430), controlPoint2: NSPoint(x: 640, y: 318))
    cup.line(to: NSPoint(x: 404, y: 300))
    cup.curve(to: NSPoint(x: 302, y: 600), controlPoint1: NSPoint(x: 324, y: 318), controlPoint2: NSPoint(x: 302, y: 430))
    cup.close()
    cup.fill()

    // Handle.
    let handle = NSBezierPath(ovalIn: NSRect(x: 600, y: 410, width: 150, height: 150))
    handle.lineWidth = 34
    cream.setStroke()
    handle.stroke()

    // Rim and coffee surface.
    cream.setFill()
    NSBezierPath(ovalIn: NSRect(x: 302, y: 572, width: 360, height: 56)).fill()
    amber.setFill()
    NSBezierPath(ovalIn: NSRect(x: 322, y: 580, width: 320, height: 40)).fill()

    // Steam.
    cream.withAlphaComponent(0.9).setStroke()
    for dx in [-80.0, 0.0, 80.0] {
        let p = NSBezierPath()
        p.lineWidth = 26
        p.lineCapStyle = .round
        let x = 482 + dx
        p.move(to: NSPoint(x: x, y: 650))
        p.curve(to: NSPoint(x: x, y: 800), controlPoint1: NSPoint(x: x + 45, y: 700), controlPoint2: NSPoint(x: x - 45, y: 750))
        p.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: "icon/AppIcon.iconset")
try? FileManager.default.removeItem(at: dir)
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: dir.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: dir.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! render(1024).write(to: URL(fileURLWithPath: "icon/AppIcon-1024.png"))
print("Wrote icon/AppIcon.iconset")
