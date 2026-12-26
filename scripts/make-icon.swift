// Draws the app icon. Run after changing it: swift scripts/make-icon.swift
import AppKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let set = FileManager.default.temporaryDirectory.appendingPathComponent("Silky-\(getpid()).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 1024)
    scale.concat()

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(colors: [NSColor(srgbRed: 0.03, green: 0.20, blue: 0.30, alpha: 1), NSColor(srgbRed: 0.10, green: 0.62, blue: 0.60, alpha: 1)])!
        .draw(in: tile, angle: 60)

    // Two smooth waves behind a bolt.
    tile.addClip()
    for (y, alpha) in [(330.0, 0.16), (230.0, 0.16)] {
        let wave = NSBezierPath()
        wave.move(to: NSPoint(x: 60, y: y))
        wave.curve(to: NSPoint(x: 964, y: y + 130), controlPoint1: NSPoint(x: 380, y: y + 320), controlPoint2: NSPoint(x: 620, y: y - 210))
        wave.line(to: NSPoint(x: 964, y: 60))
        wave.line(to: NSPoint(x: 60, y: 60))
        wave.close()
        NSColor(white: 1, alpha: alpha).setFill()
        wave.fill()
    }
    let bolt = NSBezierPath()
    for (i, p) in [(590, 800), (330, 470), (490, 470), (434, 224), (694, 554), (534, 554)].enumerated() {
        let point = NSPoint(x: p.0, y: p.1)
        if i == 0 { bolt.move(to: point) } else { bolt.line(to: point) }
    }
    bolt.close()
    bolt.lineJoinStyle = .round
    bolt.lineWidth = 44
    NSColor.white.set()
    bolt.fill()
    bolt.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", root.appendingPathComponent("app/Resources/AppIcon.icns").path]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
