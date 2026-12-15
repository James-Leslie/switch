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
    private let panel: GlassPanel
    private let previewPanel: GlassPanel

    init(onPickApp: @escaping (_ app: Int) -> Void, onPickWindow: @escaping () -> Void) {
        panel = GlassPanel(around: view, cornerRadius: Self.cornerRadius)
        previewPanel = GlassPanel(around: previewView, cornerRadius: Self.previewCornerRadius)
        view.onPick = onPickApp
        previewView.onPick = onPickWindow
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
        panel.show(at: frame)
    }

    func update(_ selection: SwitcherSelection) {
        view.selection = selection
    }

    /// Shows `card` under the selected app, as near to centred on it as the screen allows.
    /// With none, the preview goes away.
    func preview(_ card: WindowCard?) {
        guard let card, let area = panel.screen?.visibleFrame else {
            previewPanel.orderOut(nil)
            return
        }
        previewView.card = card
        let size = PreviewView.size
        let left = panel.frame.minX + view.selectedTileMidX - size.width / 2
        let frame = CGRect(
            x: min(max(left, area.minX + 10), area.maxX - 10 - size.width).rounded(),
            y: panel.frame.minY - Self.previewGap - size.height, width: size.width, height: size.height)
        previewPanel.show(at: frame)
    }

    func hide() {
        previewPanel.orderOut(nil)
        panel.orderOut(nil)
    }
}

/// The row of apps, with the selected one's name under it, and above the row a quiet line of the keys that do something with it. An app with several windows is drawn as a
/// stack of its icon.
final class SwitcherView: NSView {
    struct Item {
        let name: String
        let icon: NSImage
        let windowCount: Int
        /// Whether Q quits it. Finder is never quit.
        var canQuit = true
    }

    /// Keys, and what pressing them does.
    struct Hint: Equatable {
        let keys: [String]
        let action: String
    }

    /// The keys worth knowing about with an app selected: ↑/↓ if it has windows to go round,
    /// and what Q will do.
    static func hints(windowCount: Int, canQuit: Bool, isChoosingWindow: Bool) -> [Hint] {
        var hints: [Hint] = []
        if windowCount > 1 { hints.append(Hint(keys: ["↑", "↓"], action: "Windows")) }
        if isChoosingWindow {
            hints.append(Hint(keys: ["Q"], action: "Close Window"))
        } else if canQuit {
            hints.append(Hint(keys: ["Q"], action: "Quit"))
        }
        return hints
    }

    private static let padding: CGFloat = 20
    private static let largestTile: CGFloat = 100
    private static let smallestTile: CGFloat = 48
    private static let nameHeight: CGFloat = 20
    /// Where the tiles start: below the padding, with room for the hints above them.
    private static let rowTop = padding + 10
    /// How far the selected tile's highlight is in from its edges.
    private static let highlightInset: CGFloat = 4
    private static let nameFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    private static let hintFont = NSFont.systemFont(ofSize: 11)
    private static let keyFont = NSFont.systemFont(ofSize: 10, weight: .medium)
    /// The panel is never too narrow for the longest line of hints.
    private static let narrowest = width(of: hints(windowCount: 2, canQuit: true, isChoosingWindow: true))
        + 2 * padding
    /// The most icons in a stack, however many windows the app has.
    private static let deepestStack = 3

    var onPick: (_ app: Int) -> Void = { _ in }
    var selection = SwitcherSelection(windowCounts: []) {
        didSet { if selection != oldValue { needsDisplay = true } }
    }

    private var items: [Item] = []
    private var tile = largestTile
    /// Where the row of tiles starts: in from the edge by more than the padding when there
    /// are too few apps to be as wide as the hints.
    private var rowLeft = padding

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
        let row = tile * CGFloat(items.count)
        let width = max(row + 2 * padding, Self.narrowest)
        rowLeft = ((width - row) / 2).rounded()
        return CGSize(width: width, height: Self.rowTop + tile + Self.nameHeight + 14)
    }

    /// The middle of the selected app's tile, across the view.
    var selectedTileMidX: CGFloat { tileRect(selection.app).midX }

    // MARK: Layout (top-left origin)

    /// How far an icon is in from the edges of its tile.
    private var iconInset: CGFloat { (tile * 0.14).rounded() }

    private func tileRect(_ index: Int) -> CGRect {
        CGRect(x: rowLeft + tile * CGFloat(index), y: Self.rowTop, width: tile, height: tile)
    }

    /// The space between the top of the panel and the selected tile's highlight.
    private var hintLine: CGRect {
        CGRect(x: 0, y: 0, width: bounds.width, height: Self.rowTop + Self.highlightInset)
    }

    /// Under the selected tile and centred on it, but free to be wider, within the panel.
    private func nameRect(for name: String) -> CGRect {
        let width = min(ceil(textWidth(name, font: Self.nameFont)) + 2, 240, bounds.width - 16)
        let left = min(max(selectedTileMidX - width / 2, 8), bounds.width - 8 - width)
        return CGRect(x: left, y: Self.rowTop + tile, width: width, height: Self.nameHeight)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        for (index, item) in items.enumerated() {
            drawTile(item, in: tileRect(index), isSelected: index == selection.app)
        }
        guard items.indices.contains(selection.app) else { return }
        let item = items[selection.app]
        drawText(item.name, in: nameRect(for: item.name), font: Self.nameFont, color: .labelColor, alignment: .center)
        draw(Self.hints(windowCount: item.windowCount, canQuit: item.canQuit,
                        isChoosingWindow: selection.isChoosingWindow), in: hintLine)
    }

    // MARK: Hints

    private static let keyHeight: CGFloat = 16
    private static let keyGap: CGFloat = 3
    private static let actionGap: CGFloat = 5
    private static let hintGap: CGFloat = 16

    private static func keyWidth(_ key: String) -> CGFloat {
        max(keyHeight, ceil(textWidth(key, font: keyFont)) + 8)
    }

    private static func width(of hint: Hint) -> CGFloat {
        let keys = hint.keys.map(keyWidth).reduce(0, +) + keyGap * CGFloat(hint.keys.count - 1)
        return keys + actionGap + ceil(textWidth(hint.action, font: hintFont))
    }

    private static func width(of hints: [Hint]) -> CGFloat {
        hints.map(width(of:)).reduce(0, +) + hintGap * CGFloat(max(hints.count - 1, 0))
    }

    /// Each key as a small cap followed by what it does, the whole line centred in `line`.
    private func draw(_ hints: [Hint], in line: CGRect) {
        var x = (line.midX - Self.width(of: hints) / 2).rounded()
        let color = NSColor.secondaryLabelColor
        for hint in hints {
            for key in hint.keys {
                let width = Self.keyWidth(key)
                let cap = CGRect(x: x, y: (line.midY - Self.keyHeight / 2).rounded(), width: width, height: Self.keyHeight)
                fill(cap, radius: 4, color: .labelColor.withAlphaComponent(0.1))
                drawText(key, in: cap, font: Self.keyFont, color: color, alignment: .center)
                x += width + Self.keyGap
            }
            x += Self.actionGap - Self.keyGap
            let width = ceil(textWidth(hint.action, font: Self.hintFont))
            drawText(hint.action, in: CGRect(x: x, y: line.minY, width: width + 1, height: line.height),
                     font: Self.hintFont, color: color, alignment: .left)
            x += width + Self.hintGap
        }
    }

    private func drawTile(_ item: Item, in rect: CGRect, isSelected: Bool) {
        if isSelected {
            fill(rect.insetBy(dx: Self.highlightInset, dy: Self.highlightInset), radius: 16, color: .labelColor.withAlphaComponent(0.12))
        }
        let icon = rect.insetBy(dx: iconInset, dy: iconInset)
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

/// The window that would be chosen, as a card.
final class PreviewView: NSView {
    /// The space the picture has; it keeps its shape within it.
    static let pictureSize = CGSize(width: 280, height: 175)
    /// The same whatever is shown, so the preview doesn't jump about from window to window.
    static let size = WindowCard.size(forPicture: pictureSize)

    var onPick: () -> Void = {}
    var card: WindowCard? {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        card?.draw(in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        onPick()
    }
}
