import AppKit

/// The menu bar icon: the switcher's row as three cards, the one in the middle chosen.
///
/// It's drawn in code rather than taken from an SF Symbol so that it fills the menu bar's
/// height and every edge lands on a whole pixel, on Retina and non-Retina displays alike.
/// That is what keeps it crisp.
enum StatusIcon {
    static func make() -> NSImage {
        let image = NSImage(size: CGSize(width: 18, height: 18), flipped: false) { _ in
            // The cards either side, fainter: a template image keeps how solid each part is.
            NSColor.black.withAlphaComponent(0.45).set()
            for x: CGFloat in [0, 14] {
                NSBezierPath(roundedRect: CGRect(x: x, y: 5, width: 4, height: 8), xRadius: 1, yRadius: 1).fill()
            }
            // The chosen one, solid, a point clear of the others on each side.
            NSColor.black.set()
            NSBezierPath(roundedRect: CGRect(x: 5, y: 3, width: 8, height: 12), xRadius: 2, yRadius: 2).fill()
            return true
        }
        // A template image takes its colour from the menu bar, light or dark.
        image.isTemplate = true
        image.accessibilityDescription = "Switch"
        return image
    }
}
