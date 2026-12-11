import AppKit

/// What the switcher shows: a glass panel with the row of apps, in the middle of the screen
/// with the pointer, and under it, while a window is being chosen, a smaller one previewing
/// that window. Neither takes focus, so the app in front keeps it until a choice is made.
final class SwitcherPanel {
    static let cornerRadius: CGFloat = 28
    static let previewCornerRadius: CGFloat = 20
    /// The space between the row of apps and the preview under it.
    static let previewGap: CGFloat = 10

    private let view = SwitcherView()
    private let previewView = PreviewView()
    private let panel: NSPanel
    private let previewPanel: NSPanel

    init(onPickApp: @escaping (_ app: Int) -> Void, onPickWindow: @escaping () -> Void) {
        panel = Self.glassPanel(around: view, cornerRadius: Self.cornerRadius)
        previewPanel = Self.glassPanel(around: previewView, cornerRadius: Self.previewCornerRadius)
        view.onPick = onPickApp
        previewView.onPick = onPickWindow
    }

    private static func glassPanel(around view: NSView, cornerRadius: CGFloat) -> NSPanel {
        // Borderless, so it can't become the key window.
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        glass.contentView = view
        panel.contentView = glass
        return panel
    }

    func present(_ items: [SwitcherView.Item], selection: SwitcherSelection) {
        // On the screen with the pointer, and once showing, it stays where it is.
        guard let screen = (panel.isVisible ? panel.screen : nil)
            ?? NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
            ?? NSScreen.main
        else { return }
        let area = screen.visibleFrame
        let size = view.load(items, selection: selection, maxWidth: area.width - 80)
        let frame = CGRect(
            x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
            width: size.width, height: size.height)
        panel.setFrame(frame, display: false)
        view.frame = CGRect(origin: .zero, size: size)
        panel.orderFrontRegardless()
    }

    func update(_ selection: SwitcherSelection) {
        view.selection = selection
    }

    /// Shows `content` under the selected app, as near to centred on it as the screen allows.
    /// With none, the preview goes away.
    func preview(_ content: PreviewView.Content?) {
        guard let content, let area = panel.screen?.visibleFrame else {
            previewPanel.orderOut(nil)
            return
        }
        previewView.content = content
        let size = PreviewView.size
        let left = panel.frame.minX + view.selectedTileMidX - size.width / 2
        let frame = CGRect(
            x: min(max(left, area.minX + 10), area.maxX - 10 - size.width).rounded(),
            y: panel.frame.minY - Self.previewGap - size.height, width: size.width, height: size.height)
        previewPanel.setFrame(frame, display: false)
        previewView.frame = CGRect(origin: .zero, size: size)
        previewPanel.orderFrontRegardless()
    }

    func hide() {
        previewPanel.orderOut(nil)
        panel.orderOut(nil)
    }
}

/// The row of apps, with the selected one's name under it. An app with several windows is
/// drawn as a stack of its icon.
final class SwitcherView: NSView {
    struct Item {
        let name: String
        let icon: NSImage
        let windowCount: Int
    }

    private static let padding: CGFloat = 20
    private static let largestTile: CGFloat = 100
    private static let smallestTile: CGFloat = 48
    private static let nameHeight: CGFloat = 20
    /// The most icons in a stack, however many windows the app has.
    private static let deepestStack = 3

    var onPick: (_ app: Int) -> Void = { _ in }
    var selection = SwitcherSelection(windowCounts: []) {
        didSet { if selection != oldValue { needsDisplay = true } }
    }

    private var items: [Item] = []
    private var tile = largestTile

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Takes the apps to show and returns the size they need, no wider than `maxWidth` if
    /// the tiles can shrink enough.
    func load(_ items: [Item], selection: SwitcherSelection, maxWidth: CGFloat) -> CGSize {
        self.items = items
        needsDisplay = true
        let padding = Self.padding
        let fit = ((maxWidth - 2 * padding) / CGFloat(max(items.count, 1))).rounded(.down)
        tile = min(Self.largestTile, max(Self.smallestTile, fit))
        self.selection = selection
        return CGSize(width: tile * CGFloat(items.count) + 2 * padding, height: padding + tile + Self.nameHeight + 14)
    }

    /// The middle of the selected app's tile, across the view.
    var selectedTileMidX: CGFloat { tileRect(selection.app).midX }

    // MARK: Layout (top-left origin)

    private func tileRect(_ index: Int) -> CGRect {
        CGRect(x: Self.padding + tile * CGFloat(index), y: Self.padding, width: tile, height: tile)
    }

    /// Under the selected tile and centred on it, but free to be wider, within the panel.
    private var nameRect: CGRect {
        let width = min(bounds.width - 16, 240)
        let left = min(max(selectedTileMidX - width / 2, 8), bounds.width - 8 - width)
        return CGRect(x: left, y: Self.padding + tile, width: width, height: Self.nameHeight)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        for (index, item) in items.enumerated() {
            drawTile(item, in: tileRect(index), isSelected: index == selection.app)
        }
        guard items.indices.contains(selection.app) else { return }
        drawText(items[selection.app].name, in: nameRect, font: .systemFont(ofSize: 13, weight: .medium),
                 color: .labelColor, alignment: .center)
    }

    private func drawTile(_ item: Item, in rect: CGRect, isSelected: Bool) {
        if isSelected {
            fill(rect.insetBy(dx: 4, dy: 4), radius: 16, color: .labelColor.withAlphaComponent(0.12))
        }
        let icon = rect.insetBy(dx: (tile * 0.14).rounded(), dy: (tile * 0.14).rounded())
        // One icon for each window, up to a point: the ones behind fainter, and peeking out
        // above and to the right. The stack as a whole stays in the middle of the tile.
        let depth = min(max(item.windowCount, 1), Self.deepestStack)
        let step = (tile * 0.06).rounded()
        for card in (0..<depth).reversed() {
            let shift = (CGFloat(card) - CGFloat(depth - 1) / 2) * step
            item.icon.draw(
                in: icon.offsetBy(dx: shift, dy: -shift), from: .zero, operation: .sourceOver,
                fraction: card == 0 ? 1 : 0.6 / CGFloat(card), respectFlipped: true, hints: nil)
        }
    }

    // MARK: Clicks

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let app = items.indices.first(where: { tileRect($0).contains(point) }) {
            onPick(app)
        }
    }
}

/// The window that would be chosen: a picture of it, its title, and which of the app's
/// windows it is.
final class PreviewView: NSView {
    struct Content {
        let title: String
        let isMinimized: Bool
        /// Which of the app's windows this is, counting from 1, and how many it has.
        let position: Int
        let count: Int
        /// Nil until it has been taken, and always if Switch may not take one.
        let picture: CGImage?
        /// The app's icon, which stands in for the picture.
        let icon: NSImage
    }

    /// The space the picture has; it keeps its shape within it.
    static let pictureSize = CGSize(width: 280, height: 175)
    private static let padding: CGFloat = 10
    private static let titleHeight: CGFloat = 18
    private static let detailHeight: CGFloat = 16
    /// The same whatever is shown, so the preview doesn't jump about from window to window.
    static let size = CGSize(
        width: pictureSize.width + 2 * padding,
        height: padding + pictureSize.height + 8 + titleHeight + detailHeight + padding)

    var onPick: () -> Void = {}
    var content: Content? {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let content else { return }
        let space = CGRect(origin: CGPoint(x: Self.padding, y: Self.padding), size: Self.pictureSize)
        if let picture = content.picture {
            draw(picture, in: space)
        } else {
            fill(space, radius: 10, color: .labelColor.withAlphaComponent(0.06))
            let icon = CGRect(x: space.midX - 36, y: space.midY - 36, width: 72, height: 72)
            content.icon.draw(in: icon, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        let title = CGRect(x: space.minX, y: space.maxY + 8, width: space.width, height: Self.titleHeight)
        drawText(content.title.isEmpty ? "Untitled" : content.title, in: title,
                 font: .systemFont(ofSize: 13, weight: .medium), color: .labelColor, alignment: .center)
        let details = [content.count > 1 ? "\(content.position) of \(content.count)" : nil,
                       content.isMinimized ? "Minimised" : nil]
        drawText(details.compactMap { $0 }.joined(separator: " · "),
                 in: title.offsetBy(dx: 0, dy: Self.titleHeight).insetBy(dx: 0, dy: (Self.titleHeight - Self.detailHeight) / 2),
                 font: .systemFont(ofSize: 11), color: .secondaryLabelColor, alignment: .center)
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

    override func mouseDown(with event: NSEvent) {
        onPick()
    }
}

private func fill(_ rect: CGRect, radius: CGFloat, color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

/// One line, centred vertically in `rect`, cut short with an ellipsis if it won't fit.
private func drawText(_ text: String, in rect: CGRect, font: NSFont, color: NSColor, alignment: NSTextAlignment) {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    style.alignment = alignment
    let height = ceil(font.ascender - font.descender)
    let line = CGRect(x: rect.minX, y: (rect.midY - height / 2).rounded(), width: rect.width, height: height)
    (text as NSString).draw(
        with: line, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
        attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style], context: nil)
}
