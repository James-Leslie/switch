// Draws Switch's app icon and writes it as an .icns file.
// Usage: swift Scripts/make-icon.swift Resources/AppIcon.icns
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.icns")

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    let unit = CGFloat(pixels) / 1024
    context.scaleBy(x: unit, y: unit)

    // The standard macOS icon shape: an 824pt rounded square centred on a 1024pt canvas.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: body, xRadius: 186, yRadius: 186)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    NSColor.black.setFill()
    shape.fill()
    context.restoreGState()

    context.saveGState()
    shape.addClip()
    NSGradient(colors: [
        NSColor(srgbRed: 0.24, green: 0.25, blue: 0.29, alpha: 1),
        NSColor(srgbRed: 0.09, green: 0.09, blue: 0.11, alpha: 1),
    ])!.draw(in: body, angle: -90)
    // A faint highlight along the top edge.
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.14), NSColor.white.withAlphaComponent(0)])!
        .draw(in: CGRect(x: body.minX, y: body.maxY - 260, width: body.width, height: 260), angle: -90)
    context.restoreGState()

    // The switcher's row, as three cards: the one in the middle chosen, the ones either side
    // waiting their turn.
    let chosen = CGRect(x: 380, y: 269, width: 264, height: 396)
    for x in [chosen.minX - 33 - 132, chosen.maxX + 33] {
        let beside = CGRect(x: x, y: chosen.midY - 132, width: 132, height: 264)
        NSColor.white.withAlphaComponent(0.62).setFill()
        NSBezierPath(roundedRect: beside, xRadius: 34, yRadius: 34).fill()
    }

    // The chosen app's other windows, peeking out above it as they do in the switcher.
    for (step, alpha) in [(2, 0.28), (1, 0.5)] {
        let behind = chosen.insetBy(dx: CGFloat(step) * 22, dy: 0).offsetBy(dx: 0, dy: CGFloat(step) * 45)
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: behind, xRadius: 40, yRadius: 40).fill()
    }
    NSGradient(colors: [
        NSColor(srgbRed: 0.33, green: 0.62, blue: 1.0, alpha: 1),
        NSColor(srgbRed: 0.10, green: 0.42, blue: 0.96, alpha: 1),
    ])!.draw(in: NSBezierPath(roundedRect: chosen, xRadius: 44, yRadius: 44), angle: -90)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("Switch-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try render(pixels: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try render(pixels: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
exit(iconutil.terminationStatus)
