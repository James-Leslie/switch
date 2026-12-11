import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

/// A made-up desktop for the README's animations to play out on: a plain wallpaper, a menu
/// bar, and windows of apps that don't exist. Nothing in the pictures comes from the real
/// screen. Everything is measured in points from the top-left corner.
enum Stage {
    static let size = CGSize(width: 900, height: 600)
    static let menuBarHeight: CGFloat = 24
    /// The screen without its menu bar, which is what windows snap within.
    static let usableArea = CGRect(x: 0, y: menuBarHeight, width: size.width, height: size.height - menuBarHeight)

    private static let scale: CGFloat = 2
    private static let outputSize = CGSize(width: 960, height: 640)
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// One frame of an animation, and how long it stays up.
    typealias Frame = (image: CGImage, seconds: Double)

    /// A made-up app.
    struct App {
        let name: String
        let color: NSColor
        let icon: NSImage

        init(_ name: String, symbol: String, color: NSColor) {
            self.name = name
            self.color = color
            icon = NSImage(size: CGSize(width: 128, height: 128), flipped: false) { bounds in
                let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 8), xRadius: 26, yRadius: 26)
                NSGradient(starting: color.blended(withFraction: 0.25, of: .white)!, ending: color)!.draw(in: shape, angle: -90)
                let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!.withSymbolConfiguration(
                    NSImage.SymbolConfiguration(pointSize: 52, weight: .semibold).applying(.init(paletteColors: [.white])))!
                glyph.draw(at: CGPoint(x: bounds.midX - glyph.size.width / 2, y: bounds.midY - glyph.size.height / 2),
                           from: .zero, operation: .sourceOver, fraction: 1)
                return true
            }
        }
    }

    /// One of an app's windows, on the desktop.
    struct Window {
        let app: App
        let title: String
        var frame: CGRect
    }

    /// A key shown at the foot of the picture, lit while it is being pressed.
    typealias Key = (label: String, isPressed: Bool)

    // MARK: Drawing

    /// Draws a frame: the desktop with `windows` from back to front, then whatever `overlay`
    /// adds, which is handed the desktop as drawn so far, then `keys`.
    static func picture(windows: [Window], keys: [Key] = [], overlay: (_ desktop: CGImage) -> Void = { _ in }) -> CGImage {
        let desktop = draw {
            NSColor(srgbRed: 0.45, green: 0.47, blue: 0.66, alpha: 1).setFill()
            CGRect(origin: .zero, size: size).fill()
            for window in windows { draw(window) }
            drawMenuBar(appName: windows.last?.app.name ?? "")
        }
        return draw {
            drawUnflipped(desktop, in: CGRect(origin: .zero, size: size))
            overlay(desktop)
            draw(keys)
        }
    }

    /// A window on its own, as the switcher's preview pictures it.
    static func thumbnail(of window: Window) -> CGImage {
        let frame = window.frame
        let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        return draw { draw(window, hasShadow: false) }.cropping(to: pixels)!
    }

    /// Runs `body` with a graphics context that draws in points from the top-left.
    private static func draw(_ body: () -> Void) -> CGImage {
        let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
            bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        body()
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()!
    }

    /// Images draw upside down in a top-left context; this turns one the right way up.
    private static func drawUnflipped(_ image: CGImage, in rect: CGRect) {
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }

    /// Shadows ignore the context's scale and flip, so they are given in pixels, y up. They
    /// are kept tight: a GIF has 256 colours, and a wide soft shadow breaks into bands.
    private static func withShadow(blur: CGFloat, drop: CGFloat, alpha: CGFloat, _ body: () -> Void) {
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: CGColor(gray: 0, alpha: alpha))
        body()
        context.restoreGState()
    }

    private static func text(_ string: String, at point: CGPoint, font: NSFont, color: NSColor, centred: Bool = false) {
        let text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        text.draw(at: centred ? CGPoint(x: point.x - text.size().width / 2, y: point.y) : point)
    }

    private static func drawMenuBar(appName: String) {
        NSColor.white.withAlphaComponent(0.28).setFill()
        CGRect(x: 0, y: 0, width: size.width, height: menuBarHeight).fill()
        text(appName, at: CGPoint(x: 18, y: 4), font: .systemFont(ofSize: 12, weight: .bold), color: .white)
    }

    private static func draw(_ window: Window, hasShadow: Bool = true) {
        let frame = window.frame
        let outline = NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10)
        withShadow(blur: 10, drop: 4, alpha: hasShadow ? 0.28 : 0) {
            NSColor.white.setFill()
            outline.fill()
        }
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()

        let titleBar = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: 30)
        NSColor(srgbRed: 0.93, green: 0.93, blue: 0.95, alpha: 1).setFill()
        titleBar.fill()
        for (index, light) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            light.setFill()
            NSBezierPath(ovalIn: CGRect(x: frame.minX + 12 + CGFloat(index) * 18, y: frame.minY + 10, width: 10, height: 10)).fill()
        }
        text(window.title, at: CGPoint(x: frame.midX, y: frame.minY + 8), font: .systemFont(ofSize: 11, weight: .semibold),
             color: NSColor(white: 0.35, alpha: 1), centred: true)

        // The contents: a block in the app's colour, and some lines of "text".
        let content = frame.insetBy(dx: 22, dy: 0)
        window.app.color.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: CGRect(x: content.minX, y: titleBar.maxY + 20, width: content.width, height: 56),
                     xRadius: 8, yRadius: 8).fill()
        NSColor(white: 0.88, alpha: 1).setFill()
        var y = titleBar.maxY + 96
        for width in [0.92, 0.78, 0.86, 0.6, 0.9, 0.7, 0.82, 0.5, 0.88, 0.74, 0.8, 0.64] as [CGFloat] where y < frame.maxY - 20 {
            NSBezierPath(roundedRect: CGRect(x: content.minX, y: y, width: content.width * width, height: 8),
                         xRadius: 4, yRadius: 4).fill()
            y += 22
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// A stand-in for the switcher's glass, which only exists on a real screen: the desktop
    /// behind it, blurred and darkened. `contents` then draws from the panel's top-left.
    static func drawGlassPanel(over desktop: CGImage, in rect: CGRect, cornerRadius: CGFloat, contents: () -> Void) {
        let outline = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
        withShadow(blur: 16, drop: 8, alpha: 0.4) {
            NSColor.black.setFill()
            outline.fill()
        }
        let blur = CIImage(cgImage: desktop).clampedToExtent()
            .applyingGaussianBlur(sigma: 30 * scale)
            .cropped(to: CGRect(x: 0, y: 0, width: desktop.width, height: desktop.height))
        let blurred = CIContext().createCGImage(blur, from: blur.extent)!

        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        drawUnflipped(blurred, in: CGRect(origin: .zero, size: size))
        NSColor(white: 0.11, alpha: 0.84).setFill()
        rect.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.2).setStroke()
        let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: cornerRadius, yRadius: cornerRadius)
        edge.lineWidth = 1
        edge.stroke()

        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        NSAppearance(named: .darkAqua)!.performAsCurrentDrawingAppearance(contents)
        context.restoreGState()
    }

    private static func draw(_ keys: [Key]) {
        let height: CGFloat = 40
        let widths = keys.map { max(height, CGFloat($0.label.count) * 11 + 22) }
        var x = (size.width - widths.reduce(0, +) - CGFloat(keys.count - 1) * 8) / 2
        for (key, width) in zip(keys, widths) {
            let cap = CGRect(x: x, y: size.height - 62, width: width, height: height)
            withShadow(blur: 6, drop: 2, alpha: 0.3) {
                (key.isPressed ? NSColor.white : NSColor(white: 0.12, alpha: 0.78)).setFill()
                NSBezierPath(roundedRect: cap, xRadius: 9, yRadius: 9).fill()
            }
            text(key.label, at: CGPoint(x: cap.midX, y: cap.minY + 9), font: .systemFont(ofSize: 17, weight: .medium),
                 color: key.isPressed ? NSColor(white: 0.1, alpha: 1) : .white, centred: true)
            x += width + 8
        }
    }

    // MARK: Writing

    static func writeGIF(_ frames: [Frame], to url: URL) {
        let gif = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil)!
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for frame in frames {
            // Saved a little over half size, which is plenty for a README and keeps the file small.
            let small = CGContext(
                data: nil, width: Int(outputSize.width), height: Int(outputSize.height), bitsPerComponent: 8,
                bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            small.interpolationQuality = .high
            small.draw(frame.image, in: CGRect(origin: .zero, size: outputSize))
            let timing = [kCGImagePropertyGIFDelayTime: frame.seconds, kCGImagePropertyGIFUnclampedDelayTime: frame.seconds]
            CGImageDestinationAddImage(gif, small.makeImage()!, [kCGImagePropertyGIFDictionary: timing] as CFDictionary)
        }
        guard CGImageDestinationFinalize(gif) else { fatalError("couldn't write \(url.path)") }
        print("wrote \(url.lastPathComponent): \(frames.count) frames")
    }
}
