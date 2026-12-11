import AppKit
import Carbon.HIToolbox

/// Where the selection is among `count` things laid out in rows, `columns` across. ← and →
/// step through them in order, ↑ and ↓ move a row, and all of them stop at the ends.
struct GridSelection: Equatable {
    let count: Int
    let columns: Int
    private(set) var index = 0

    init(count: Int, columns: Int) {
        self.count = count
        self.columns = max(columns, 1)
    }

    mutating func move(across: Int = 0, down: Int = 0) {
        guard count > 0 else { return }
        index = min(max(index + across, 0), count - 1)
        let below = index + down * columns
        if (0..<count).contains(below) {
            index = below
        } else if down > 0, index / columns < (count - 1) / columns {
            // The last row stops short of this column: its last one is the nearest.
            index = count - 1
        }
    }
}

/// When a window has been snapped into half of a screen, offers the other windows for the
/// half beside it: pictures of them in that space, to choose from with the arrows and Return
/// or a click. Esc, any other key or a click elsewhere turns the offer down.
final class SnapAssist {
    struct Candidate {
        let app: NSRunningApplication
        let window: AppWindow
    }

    /// Called with the window chosen, and the space it was chosen for.
    var onPick: (Candidate, CGRect) -> Void = { _, _ in }

    private let recents: RecentApps
    private let view = SnapAssistView()
    private let panel: GlassPanel
    /// The windows on offer; none when no offer is being made.
    private var candidates: [Candidate] = []
    /// The space they're offered, in Accessibility's coordinates.
    private var space = CGRect.zero
    private var thumbnails: Thumbnails?

    init(recents: RecentApps) {
        self.recents = recents
        panel = GlassPanel(around: view, cornerRadius: SwitcherPanel.cornerRadius)
        panel.takesKeyboard = true
        panel.onResignKey = { [weak self] in self?.dismiss() }
        view.onPick = { [weak self] index in self?.pick(index) }
        view.onCancel = { [weak self] in self?.dismiss() }
    }

    /// Offers `space` to every window but `snapped`, the one just put beside it. If a window
    /// is snapped there already, the space is taken and there is nothing to ask.
    func offer(toFill space: CGRect, beside snapped: AXUIElement) {
        let others = recents.apps
            .flatMap { app in AppWindow.all(of: app).map { Candidate(app: app, window: $0) } }
            .filter { !$0.window.isMinimized && !CFEqual($0.window.element, snapped) }
        let isTaken = others.contains { $0.window.element.frame.map { Snapping.isSnapped($0, to: space) } == true }
        guard !isTaken else { return }
        show(others.filter { $0.window.element.canSet(kAXSizeAttribute) }, toFill: space)
    }

    /// Shows as many of `candidates` as fit in `space`, the first of them selected.
    func show(_ candidates: [Candidate], toFill space: CGRect) {
        dismiss()
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let area = Snapping.accessibilityRect(space, mainScreenHeight: mainHeight)
        let (columns, rows) = SnapAssistView.capacity(of: area.size)
        let shown = Array(candidates.prefix(columns * rows))
        guard !shown.isEmpty else { return }
        self.candidates = shown
        self.space = space

        let thumbnails = Thumbnails(fitting: SnapAssistView.pictureSize) { [weak self] in
            guard let self else { return }
            self.view.cards = self.cards
        }
        self.thumbnails = thumbnails
        thumbnails.load(shown.compactMap(\.window.id))

        let size = view.load(cards, columns: min(columns, shown.count))
        panel.show(at: Snapping.centred(size, in: area))
        // The keyboard comes to the panel without Switch coming forward.
        panel.makeKey()
        panel.makeFirstResponder(view)
    }

    func dismiss() {
        guard !candidates.isEmpty else { return }
        candidates = []
        thumbnails = nil
        panel.orderOut(nil)
    }

    private var cards: [WindowCard] {
        candidates.map { candidate in
            WindowCard(
                title: candidate.window.title, detail: candidate.app.localizedName ?? "",
                picture: candidate.window.id.flatMap { thumbnails?.images[$0] }, icon: candidate.app.displayIcon)
        }
    }

    private func pick(_ index: Int) {
        guard candidates.indices.contains(index) else { return }
        let candidate = candidates[index]
        dismiss()
        onPick(candidate, space)
    }
}

/// The windows the snap assist offers, as a grid of cards.
final class SnapAssistView: NSView {
    /// The space each window's picture has.
    static let pictureSize = CGSize(width: 192, height: 120)
    private static let cell = WindowCard.size(forPicture: pictureSize)
    private static let padding: CGFloat = 12
    private static let mostColumns = 4
    private static let mostRows = 3

    var onPick: (_ index: Int) -> Void = { _ in }
    var onCancel: () -> Void = {}
    var cards: [WindowCard] = [] {
        didSet { needsDisplay = true }
    }

    private var selection = GridSelection(count: 0, columns: 1)

    override var isFlipped: Bool { true }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// How many cards across and down fit in a space of `size`, with some room round them.
    static func capacity(of size: CGSize) -> (columns: Int, rows: Int) {
        let room = CGSize(width: size.width - 2 * padding - 60, height: size.height - 2 * padding - 60)
        return (min(max(Int(room.width / cell.width), 1), mostColumns), min(max(Int(room.height / cell.height), 1), mostRows))
    }

    /// Takes the cards to show, `columns` across, and returns the size they need.
    func load(_ cards: [WindowCard], columns: Int) -> CGSize {
        self.cards = cards
        selection = GridSelection(count: cards.count, columns: columns)
        let rows = (cards.count + selection.columns - 1) / selection.columns
        return CGSize(
            width: CGFloat(selection.columns) * Self.cell.width + 2 * Self.padding,
            height: CGFloat(rows) * Self.cell.height + 2 * Self.padding)
    }

    private func cellRect(_ index: Int) -> CGRect {
        CGRect(
            origin: CGPoint(
                x: Self.padding + CGFloat(index % selection.columns) * Self.cell.width,
                y: Self.padding + CGFloat(index / selection.columns) * Self.cell.height),
            size: Self.cell)
    }

    override func draw(_ dirtyRect: NSRect) {
        for (index, card) in cards.enumerated() {
            let rect = cellRect(index)
            if index == selection.index {
                fill(rect.insetBy(dx: 2, dy: 2), radius: 16, color: .labelColor.withAlphaComponent(0.12))
            }
            card.draw(in: rect)
        }
    }

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_LeftArrow: selection.move(across: -1)
        case kVK_RightArrow: selection.move(across: 1)
        case kVK_UpArrow: selection.move(down: -1)
        case kVK_DownArrow: selection.move(down: 1)
        case kVK_Return, kVK_ANSI_KeypadEnter: onPick(selection.index)
        default: onCancel()
        }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = cards.indices.first(where: { cellRect($0).contains(point) }) {
            onPick(index)
        }
    }
}
