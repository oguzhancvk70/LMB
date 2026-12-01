import AppKit
let out = CommandLine.arguments[1]
let sizes = [16, 32, 64, 128, 256, 512, 1024]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let bg = NSBezierPath(roundedRect: NSRect(x: s*0.1, y: s*0.1, width: s*0.8, height: s*0.8), xRadius: s*0.18, yRadius: s*0.18)
    NSGradient(starting: NSColor(red: 0.13, green: 0.17, blue: 0.24, alpha: 1), ending: NSColor(red: 0.05, green: 0.07, blue: 0.11, alpha: 1))!.draw(in: bg, angle: -90)
    let body = NSRect(x: s*0.24, y: s*0.33, width: s*0.46, height: s*0.34)
    let outline = NSBezierPath(roundedRect: body, xRadius: s*0.05, yRadius: s*0.05)
    outline.lineWidth = s*0.025
    NSColor.white.setStroke(); outline.stroke()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: body.maxX + s*0.015, y: s*0.45, width: s*0.04, height: s*0.1), xRadius: s*0.015, yRadius: s*0.015).fill()
    NSColor(red: 0.27, green: 0.85, blue: 0.45, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: body.minX + s*0.035, y: body.minY + s*0.035, width: body.width*0.62, height: body.height - s*0.07), xRadius: s*0.025, yRadius: s*0.025).fill()
    let heart = NSBezierPath()
    let cx = body.midX, cy = body.midY - s*0.02, r = s*0.075
    heart.move(to: NSPoint(x: cx, y: cy - r*1.3))
    heart.curve(to: NSPoint(x: cx - r*1.4, y: cy + r*0.3), controlPoint1: NSPoint(x: cx - r*0.6, y: cy - r*0.7), controlPoint2: NSPoint(x: cx - r*1.4, y: cy - r*0.4))
    heart.appendArc(withCenter: NSPoint(x: cx - r*0.7, y: cy + r*0.3), radius: r*0.7, startAngle: 180, endAngle: 0, clockwise: true)
    heart.appendArc(withCenter: NSPoint(x: cx + r*0.7, y: cy + r*0.3), radius: r*0.7, startAngle: 180, endAngle: 0, clockwise: true)
    heart.curve(to: NSPoint(x: cx, y: cy - r*1.3), controlPoint1: NSPoint(x: cx + r*1.4, y: cy - r*0.4), controlPoint2: NSPoint(x: cx + r*0.6, y: cy - r*0.7))
    NSColor(red: 1, green: 0.3, blue: 0.4, alpha: 1).setFill(); heart.fill()
    NSColor.white.setStroke(); heart.lineWidth = s*0.012; heart.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for px in sizes {
    if px <= 512 { try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(px)x\(px).png")) }
    if px >= 32 { try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(px/2)x\(px/2)@2x.png")) }
}
