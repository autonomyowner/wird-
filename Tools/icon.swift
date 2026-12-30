import AppKit
// Draws the app icon at every size macOS wants. Usage: icon <output.iconset>
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func rgb(_ h: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = CGFloat(pt * scale)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let body = NSRect(x: 0, y: 0, width: px, height: px).insetBy(dx: px * 0.1, dy: px * 0.1)
    let shape = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    shape.addClip()
    NSGradient(starting: rgb(0xE1F3E6), ending: rgb(0xFAFDFA))!.draw(in: body, angle: 90)
    NSGradient(starting: rgb(0x2EBE7A, 0.5), ending: rgb(0x60D096, 0))!
        .draw(fromCenter: NSPoint(x: body.maxX, y: body.minY), radius: 0, toCenter: NSPoint(x: body.maxX, y: body.minY), radius: body.width, options: [])
    let side = body.width * 0.25, gap = body.width * 0.07, x0 = body.midX - side - gap / 2, y0 = body.midY - side - gap / 2
    for (i, c) in [0x5FB87A, 0xC6F24E, 0xC6F24E, 0x5FB87A].enumerated() {
        rgb(c).setFill()
        NSBezierPath(roundedRect: NSRect(x: x0 + CGFloat(i % 2) * (side + gap), y: y0 + CGFloat(i / 2) * (side + gap), width: side, height: side),
                     xRadius: side * 0.28, yRadius: side * 0.28).fill()
    }
    try rep.representation(using: .png, properties: [:])!
        .write(to: out.appendingPathComponent("icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
}
