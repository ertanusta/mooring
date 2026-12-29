// Draws the app icon: a mooring bollard with a rope around it.
// Usage: swift scripts/icon.swift   (writes assets/icon.png and assets/Mooring.icns)
import AppKit

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}

func rope(_ width: CGFloat, _ hex: Int, _ draw: (NSBezierPath) -> Void) {
    let path = NSBezierPath()
    draw(path)
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color(hex).setStroke()
    path.stroke()
}

/// Everything is laid out on a 1024-point canvas, with Apple's usual margin around the tile.
func drawIcon() {
    let tile = box(100, 100, 824, 824, 186)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.shadowBlurRadius = 20
    shadow.set()
    color(0x0F3A5F).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()

    tile.addClip()
    NSGradient(starting: color(0x0B2A4A), ending: color(0x1F7A9C))!.draw(in: tile, angle: 90)

    let metal = NSGradient(colors: [color(0xFFFFFF), color(0xF1F6F9), color(0xBFD0DB)])!
    metal.draw(in: box(412, 300, 200, 360, 20), angle: 0)
    metal.draw(in: box(322, 640, 380, 124, 62), angle: 0)
    metal.draw(in: box(282, 236, 460, 92, 40), angle: 0)

    let tail: (NSBezierPath) -> Void = {
        $0.move(to: NSPoint(x: 620, y: 402))
        $0.curve(to: NSPoint(x: 1000, y: 300), controlPoint1: NSPoint(x: 760, y: 420), controlPoint2: NSPoint(x: 800, y: 240))
    }
    rope(80, 0x0B2A4A, tail)
    rope(60, 0xFF9F2E, tail)
    for y in [402, 480, 558] as [CGFloat] {
        let loop: (NSBezierPath) -> Void = {
            $0.move(to: NSPoint(x: 402, y: y + 14))
            $0.curve(to: NSPoint(x: 622, y: y), controlPoint1: NSPoint(x: 460, y: y - 22), controlPoint2: NSPoint(x: 560, y: y - 22))
        }
        rope(80, 0xC96A0B, loop)
        rope(60, 0xFF9F2E, loop)
    }
}

func png(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    drawIcon()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("Mooring-\(getpid()).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for size in [16, 32, 128, 256, 512] {
    try png(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try png(512).write(to: URL(fileURLWithPath: "assets/icon.png"))
let tool = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", "assets/Mooring.icns"])
tool.waitUntilExit()
exit(tool.terminationStatus)
