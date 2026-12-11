import AppKit

/// A floating panel of glass around one view: what the switcher and the snap assist are
/// both made of. It never activates Switch, so the app in front stays in front.
final class GlassPanel: NSPanel {
    /// Whether keys go to it while it shows. Without this it can't be typed into at all.
    var takesKeyboard = false
    /// Called when it has had the keyboard and loses it, to a click elsewhere or another app.
    var onResignKey: () -> Void = {}

    private var content: NSView?

    convenience init(around view: NSView, cornerRadius: CGFloat) {
        self.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        content = view
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        glass.contentView = view
        contentView = glass
    }

    /// A borderless window says no unless told otherwise.
    override var canBecomeKey: Bool { takesKeyboard }

    override func resignKey() {
        super.resignKey()
        onResignKey()
    }

    /// Shows the panel at `frame`, in front of everything, with its view filling it.
    func show(at frame: CGRect) {
        setFrame(frame, display: false)
        content?.frame = CGRect(origin: .zero, size: frame.size)
        orderFrontRegardless()
    }
}

/// A window as the switcher's preview and the snap assist show it: a picture, with its
/// title and a quieter line of detail underneath.
struct WindowCard {
    let title: String
    let detail: String
    /// Nil until it has been taken, and always if Switch may not take one.
    let picture: CGImage?
    /// The app's icon, which stands in for the picture.
    let icon: NSImage

    private static let padding: CGFloat = 10
    private static let titleHeight: CGFloat = 18
    private static let detailHeight: CGFloat = 16

    /// The size of a card whose picture has `pictureSize` to fit in.
    static func size(forPicture pictureSize: CGSize) -> CGSize {
        CGSize(
            width: pictureSize.width + 2 * padding,
            height: padding + pictureSize.height + 8 + titleHeight + detailHeight + padding)
    }

    /// Draws the card to fill `rect`, in a view with a top-left origin.
    func draw(in rect: CGRect) {
        let padding = Self.padding
        let space = CGRect(
            x: rect.minX + padding, y: rect.minY + padding, width: rect.width - 2 * padding,
            height: rect.height - 2 * padding - 8 - Self.titleHeight - Self.detailHeight)
        if let picture {
            draw(picture, in: space)
        } else {
            fill(space, radius: 10, color: .labelColor.withAlphaComponent(0.06))
            let side = min(72, space.height - 16)
            icon.draw(in: CGRect(x: space.midX - side / 2, y: space.midY - side / 2, width: side, height: side),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        let titleLine = CGRect(x: space.minX, y: space.maxY + 8, width: space.width, height: Self.titleHeight)
        drawText(title.isEmpty ? "Untitled" : title, in: titleLine, font: .systemFont(ofSize: 13, weight: .medium),
                 color: .labelColor, alignment: .center)
        let detailLine = CGRect(x: space.minX, y: titleLine.maxY, width: space.width, height: Self.detailHeight)
        drawText(detail, in: detailLine, font: .systemFont(ofSize: 11), color: .secondaryLabelColor, alignment: .center)
    }

    /// As big as fits in `space` and in the middle of it, with rounded corners and a hairline
    /// round it to set a dark window off from the glass.
    private func draw(_ picture: CGImage, in space: CGRect) {
        let scale = min(space.width / CGFloat(picture.width), space.height / CGFloat(picture.height))
        let size = CGSize(width: (CGFloat(picture.width) * scale).rounded(), height: (CGFloat(picture.height) * scale).rounded())
        let rect = CGRect(
            x: (space.midX - size.width / 2).rounded(), y: (space.midY - size.height / 2).rounded(),
            width: size.width, height: size.height)
        let outline = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        NSImage(cgImage: picture, size: size)
            .draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        NSColor.labelColor.withAlphaComponent(0.2).setStroke()
        NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8).stroke()
    }
}

func fill(_ rect: CGRect, radius: CGFloat, color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

/// One line, centred vertically in `rect`, cut short with an ellipsis if it won't fit.
func drawText(_ text: String, in rect: CGRect, font: NSFont, color: NSColor, alignment: NSTextAlignment) {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    style.alignment = alignment
    let height = ceil(font.ascender - font.descender)
    let line = CGRect(x: rect.minX, y: (rect.midY - height / 2).rounded(), width: rect.width, height: height)
    (text as NSString).draw(
        with: line, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
        attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style], context: nil)
}
