import AppKit

// One vector master at every macOS icon scale, including 16 pt.
func drawMark(size: Int, inset: CGFloat) throws -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.translateBy(x: CGFloat(size) * inset, y: CGFloat(size) * inset)
    let scale = CGFloat(size) * (1 - 2 * inset) / 100
    cg.scaleBy(x: scale, y: scale)
    NSColor.black.setFill()
    NSBezierPath(roundedRect: NSMakeRect(0, 0, 100, 100), xRadius: 23, yRadius: 23).fill()
    NSColor.white.setStroke()
    let shackle = NSBezierPath()
    shackle.move(to: NSPoint(x: 33, y: 53))
    shackle.line(to: NSPoint(x: 33, y: 65))
    shackle.appendArc(withCenter: NSPoint(x: 50, y: 65), radius: 17,
                      startAngle: 180, endAngle: 0, clockwise: true)
    shackle.line(to: NSPoint(x: 67, y: 53))
    shackle.lineWidth = 8
    shackle.stroke()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSMakeRect(16, 15, 68, 44), xRadius: 10, yRadius: 10).fill()
    NSColor.black.setFill()
    for x: CGFloat in [28, 45, 62] {
        NSBezierPath(roundedRect: NSMakeRect(x, 39, 10, 9), xRadius: 2.5, yRadius: 2.5).fill()
    }
    NSBezierPath(roundedRect: NSMakeRect(28, 26, 44, 7), xRadius: 3.5, yRadius: 3.5).fill()
    context.flushGraphics()
    return bitmap.representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let set = folder.appendingPathComponent("Pin.iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
    for factor in 1...2 {
        let suffix = factor == 1 ? "" : "@2x"
        let url = set.appendingPathComponent("icon_\(side)x\(side)\(suffix).png")
        try drawMark(size: side * factor, inset: 0.10).write(to: url, options: .withoutOverwriting)
    }
}
try drawMark(size: 128, inset: 0).write(to: folder.appendingPathComponent("Mark.png"), options: .withoutOverwriting)
