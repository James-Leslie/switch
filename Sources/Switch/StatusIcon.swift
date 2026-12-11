import AppKit

/// The menu bar icon: a screen with a window snapped to its left half.
///
/// It's drawn in code rather than taken from an SF Symbol so that it fills the menu bar's
/// height and every edge lands on a whole pixel, on Retina and non-Retina displays alike.
/// That is what keeps it crisp.
enum StatusIcon {
    static func make() -> NSImage {
        let image = NSImage(size: CGSize(width: 18, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // Pixels per point for the display being drawn to.
            let scale = abs(context.ctm.a)
            // 3 px on Retina, 1 px otherwise: always a whole number of pixels.
            let lineWidth: CGFloat = scale >= 1.5 ? 1.5 : 1
            NSColor.black.set()

            // The screen. Its outer edge sits on whole points; the stroke is centred half
            // its width inside that, so both of its edges fall on pixel boundaries.
            let screen = CGRect(x: 1, y: 3, width: 16, height: 12)
            let outline = NSBezierPath(
                roundedRect: screen.insetBy(dx: lineWidth / 2, dy: lineWidth / 2),
                xRadius: 3 - lineWidth / 2, yRadius: 3 - lineWidth / 2)
            outline.lineWidth = lineWidth
            outline.stroke()

            // The window: the left half, solid, following the screen's corners.
            NSBezierPath(roundedRect: screen, xRadius: 3, yRadius: 3).addClip()
            CGRect(x: screen.minX, y: screen.minY, width: screen.width / 2, height: screen.height).fill()
            return true
        }
        // A template image takes its colour from the menu bar, light or dark.
        image.isTemplate = true
        image.accessibilityDescription = "Switch"
        return image
    }
}
