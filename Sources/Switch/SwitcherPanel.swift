import AppKit

/// The floating panel the switcher shows: glass, in the middle of the screen with the
/// pointer. It never takes focus, so the app in front keeps it until a choice is made.
final class SwitcherPanel {
    private let panel: NSPanel
    private let view = SwitcherView()

    init(onPick: @escaping (_ app: Int, _ window: Int) -> Void) {
        // Borderless, so it can't become the key window.
        panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 400, height: 200),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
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
        glass.cornerRadius = 28
        glass.contentView = view
        view.autoresizingMask = [.width, .height]
        panel.contentView = glass
        view.onPick = onPick
    }

    var isVisible: Bool { panel.isVisible }

    func present(_ items: [SwitcherView.Item], selection: SwitcherSelection) {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens[0]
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

    func hide() {
        panel.orderOut(nil)
    }
}

/// What the switcher draws: a row of apps, and under it the selected app's windows.
final class SwitcherView: NSView {
    struct Item {
        struct Window {
            let title: String
            let isMinimized: Bool
        }

        let name: String
        let icon: NSImage
        let windows: [Window]
    }

    private static let padding: CGFloat = 20
    private static let largestTile: CGFloat = 100
    private static let smallestTile: CGFloat = 48
    private static let nameHeight: CGFloat = 22
    private static let rowHeight: CGFloat = 30
    private static let listWidth: CGFloat = 460
    /// Windows shown at once; with more, the list scrolls to keep the selected one in view.
    private static let mostRows = 8

    var onPick: (_ app: Int, _ window: Int) -> Void = { _, _ in }
    var selection = SwitcherSelection(windowCounts: []) {
        didSet { needsDisplay = true }
    }

    private var items: [Item] = []
    private var tile = largestTile
    private var rows = 1

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Takes the apps to show and returns the size they need, no wider than `maxWidth` if
    /// the tiles can shrink enough. The list's height is the same whichever app is
    /// selected, so the panel doesn't jump about while switching.
    func load(_ items: [Item], selection: SwitcherSelection, maxWidth: CGFloat) -> CGSize {
        self.items = items
        let padding = Self.padding
        let fit = ((maxWidth - 2 * padding) / CGFloat(max(items.count, 1))).rounded(.down)
        tile = min(Self.largestTile, max(Self.smallestTile, fit))
        rows = min(Self.mostRows, max(1, items.map(\.windows.count).max() ?? 1))
        self.selection = selection
        let width = max(Self.listWidth, tile * CGFloat(items.count)) + 2 * padding
        return CGSize(width: width.rounded(.up), height: rowRect(rows - 1).maxY + padding - 4)
    }

    // MARK: Layout (top-left origin)

    private func tileRect(_ index: Int) -> CGRect {
        let rowWidth = tile * CGFloat(items.count)
        let left = ((bounds.width - rowWidth) / 2).rounded()
        return CGRect(x: left + tile * CGFloat(index), y: Self.padding, width: tile, height: tile)
    }

    private var nameRect: CGRect {
        CGRect(
            x: ((bounds.width - Self.listWidth) / 2).rounded(), y: Self.padding + tile + 12,
            width: Self.listWidth, height: Self.nameHeight)
    }

    private func rowRect(_ slot: Int) -> CGRect {
        let name = nameRect
        return CGRect(
            x: name.minX, y: name.maxY + 6 + Self.rowHeight * CGFloat(slot), width: name.width, height: Self.rowHeight)
    }

    /// The window shown in the top row.
    private var firstShownWindow: Int { max(0, selection.window - rows + 1) }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        for (index, item) in items.enumerated() {
            drawTile(item, in: tileRect(index), isSelected: index == selection.app)
        }
        guard items.indices.contains(selection.app) else { return }
        let item = items[selection.app]

        let name = nameRect
        if item.windows.count > 1 {
            let count = "\(item.windows.count) windows"
            drawText(count, in: name.insetBy(dx: 10, dy: 0), font: .systemFont(ofSize: 11),
                     color: .tertiaryLabelColor, alignment: .right)
        }
        drawText(item.name, in: name.insetBy(dx: 10, dy: 0).divided(atDistance: name.width - 110, from: .minXEdge).slice,
                 font: .systemFont(ofSize: 13, weight: .semibold), color: .labelColor)

        guard !item.windows.isEmpty else {
            drawText("No windows on this desktop", in: rowRect(0).insetBy(dx: 10, dy: 0), font: .systemFont(ofSize: 13),
                     color: .tertiaryLabelColor)
            return
        }
        let first = firstShownWindow
        for slot in 0..<rows where item.windows.indices.contains(first + slot) {
            drawRow(item.windows[first + slot], in: rowRect(slot), isSelected: first + slot == selection.window)
        }
    }

    private func drawTile(_ item: Item, in rect: CGRect, isSelected: Bool) {
        if isSelected {
            NSColor.labelColor.withAlphaComponent(0.12).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 4, dy: 4), xRadius: 16, yRadius: 16).fill()
        }
        let icon = rect.insetBy(dx: (tile * 0.14).rounded(), dy: (tile * 0.14).rounded())
        item.icon.draw(in: icon, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

        // Apps with more than one window carry a count, so it's plain which have a list.
        guard item.windows.count > 1 else { return }
        let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        let text = "\(item.windows.count)" as NSString
        let height: CGFloat = 18
        let width = max(height, (text.size(withAttributes: [.font: font]).width + 10).rounded(.up))
        let badge = CGRect(x: icon.maxX - width + 4, y: icon.minY - 2, width: width, height: height)
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: badge, xRadius: height / 2, yRadius: height / 2).fill()
        drawText(text as String, in: badge, font: font, color: .white, alignment: .center)
    }

    private func drawRow(_ window: Item.Window, in rect: CGRect, isSelected: Bool) {
        if isSelected {
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
        }
        let color: NSColor = isSelected ? .white : window.isMinimized ? .secondaryLabelColor : .labelColor

        let symbolName = window.isMinimized ? "minus.square" : "macwindow"
        let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            .applying(.init(hierarchicalColor: isSelected ? .white : .secondaryLabelColor))
        if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) {
            let size = symbol.size
            let place = CGRect(
                x: rect.minX + 10 + (18 - size.width) / 2, y: rect.midY - size.height / 2,
                width: size.width, height: size.height)
            symbol.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        var text = CGRect(x: rect.minX + 36, y: rect.minY, width: rect.width - 46, height: rect.height)
        if window.isMinimized {
            drawText("Minimised", in: text, font: .systemFont(ofSize: 11),
                     color: isSelected ? .white.withAlphaComponent(0.8) : .tertiaryLabelColor, alignment: .right)
            text.size.width -= 70
        }
        drawText(window.title.isEmpty ? "Untitled" : window.title, in: text, font: .systemFont(ofSize: 13), color: color)
    }

    /// One line, centred vertically in `rect`, cut short with an ellipsis if it won't fit.
    private func drawText(_ text: String, in rect: CGRect, font: NSFont, color: NSColor,
                          alignment: NSTextAlignment = .left) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        style.alignment = alignment
        let height = ceil(font.ascender - font.descender)
        let line = CGRect(x: rect.minX, y: (rect.midY - height / 2).rounded(), width: rect.width, height: height)
        (text as NSString).draw(
            with: line, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style], context: nil)
    }

    // MARK: Clicks

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let app = items.indices.first(where: { tileRect($0).contains(point) }) {
            onPick(app, 0)
            return
        }
        guard items.indices.contains(selection.app) else { return }
        let first = firstShownWindow
        if let slot = (0..<rows).first(where: { rowRect($0).contains(point) }),
           items[selection.app].windows.indices.contains(first + slot) {
            onPick(selection.app, first + slot)
        }
    }

    // MARK: Preview

    /// The panel's contents as a PNG, on a plain background (the glass only exists on
    /// screen). `Switch --preview file.png` writes one, to check the layout without the
    /// keyboard.
    static func previewPNG(_ items: [Item], selection: SwitcherSelection) -> Data? {
        let view = SwitcherView()
        let size = view.load(items, selection: selection, maxWidth: 1400)
        view.frame = CGRect(origin: .zero, size: size)
        let image = NSImage(size: size, flipped: true) { bounds in
            NSColor.windowBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 28, yRadius: 28).fill()
            view.draw(bounds)
            return true
        }
        guard let tiff = image.tiffRepresentation else { return nil }
        return NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    }
}
