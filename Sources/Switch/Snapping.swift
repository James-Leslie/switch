import AppKit

enum SnapSide {
    case left, right

    var opposite: SnapSide { self == .left ? .right : .left }
}

/// Where a snap sends a window, worked out the way Windows does it. All rectangles are in
/// Accessibility's coordinates: from the top-left of the main display, y growing downward.
enum Snapping {
    /// A screen's area turned from AppKit's coordinates (bottom-left of the main display, y
    /// up) into Accessibility's. The same sum turns one back.
    static func accessibilityRect(_ rect: CGRect, mainScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Half of `area`. An odd pixel goes to the right half, so the two halves always meet.
    static func half(_ side: SnapSide, of area: CGRect) -> CGRect {
        let leftWidth = (area.width / 2).rounded(.down)
        return side == .left
            ? CGRect(x: area.minX, y: area.minY, width: leftWidth, height: area.height)
            : CGRect(x: area.minX + leftWidth, y: area.minY, width: area.width - leftWidth, height: area.height)
    }

    /// Whether a window sits in `half`. Loosely: some apps (Terminal, for one) size their
    /// windows in whole lines and characters, so they fall a little short of what was asked.
    static func isSnapped(_ frame: CGRect, to half: CGRect) -> Bool {
        abs(frame.minX - half.minX) <= 8 && abs(frame.minY - half.minY) <= 8
            && abs(frame.width - half.width) <= 40 && abs(frame.height - half.height) <= 40
    }

    /// What a snap does to a window.
    struct Move: Equatable {
        /// Where the window goes.
        let frame: CGRect
        /// The frame to keep for it from here on, to go back to when it's snapped out of its
        /// half. Nil when it has none, or has just gone back to it.
        let savedFrame: CGRect?
        /// The other half of the screen, when the window goes into a half: room for a second
        /// window beside it.
        var spaceBeside: CGRect?

        /// Into `side` of `area`.
        fileprivate static func intoHalf(_ side: SnapSide, of area: CGRect, keeping savedFrame: CGRect?) -> Move {
            Move(frame: half(side, of: area), savedFrame: savedFrame, spaceBeside: half(side.opposite, of: area))
        }
    }

    /// What a snap towards `side` does to a window at `frame`, or nil to leave it where it is.
    ///
    /// - In neither half, it goes to that half of its screen, and `frame` is kept.
    /// - In the other half, it goes back to `savedFrame`, the frame it had before it was
    ///   snapped (or, with none, to this half).
    /// - Already in that half, it moves on to the far half of the next screen that way, if
    ///   there is another screen.
    /// - Filling its screen, it goes to that half, and `savedFrame` is still kept.
    ///
    /// `screens` are the screens' usable areas, without the menu bar and Dock.
    static func move(_ side: SnapSide, frame: CGRect, screens: [CGRect], savedFrame: CGRect?) -> Move? {
        guard !screens.isEmpty else { return nil }
        let index = screenIndex(for: frame, in: screens)
        let area = screens[index]

        if isSnapped(frame, to: half(side.opposite, of: area)) {
            guard let savedFrame else { return .intoHalf(side, of: area, keeping: nil) }
            return Move(frame: restored(savedFrame, in: area), savedFrame: nil)
        }
        if isSnapped(frame, to: half(side, of: area)) {
            guard let next = neighbour(of: index, toThe: side, in: screens) else { return nil }
            return .intoHalf(side.opposite, of: screens[next], keeping: savedFrame)
        }
        return .intoHalf(side, of: area, keeping: frameToKeep(savedFrame, for: frame, in: area))
    }

    /// What it does to the window at `frame` to be chosen for `space`, the half left beside a
    /// snapped window, on whichever screen that is.
    static func place(frame: CGRect, in space: CGRect, screens: [CGRect], savedFrame: CGRect?) -> Move {
        let area = screens.isEmpty ? space : screens[screenIndex(for: frame, in: screens)]
        return Move(frame: space, savedFrame: frameToKeep(savedFrame, for: frame, in: area))
    }

    /// What filling does to a window at `frame`: it takes up its whole screen, or, filling it
    /// already, goes back to `savedFrame`. Nil to leave it where it is.
    static func fill(frame: CGRect, screens: [CGRect], savedFrame: CGRect?) -> Move? {
        guard !screens.isEmpty else { return nil }
        let area = screens[screenIndex(for: frame, in: screens)]
        guard isSnapped(frame, to: area) else {
            return Move(frame: area, savedFrame: frameToKeep(savedFrame, for: frame, in: area))
        }
        return savedFrame.map { Move(frame: restored($0, in: area), savedFrame: nil) }
    }

    /// The frame to go back to once a window at `frame` is snapped: the one already kept if a
    /// snap put it where it is, in a half of `area` or filling it, and otherwise `frame`.
    private static func frameToKeep(_ savedFrame: CGRect?, for frame: CGRect, in area: CGRect) -> CGRect? {
        let places = [area, half(.left, of: area), half(.right, of: area)]
        return places.contains { isSnapped(frame, to: $0) } ? savedFrame : frame
    }

    /// Where a window goes back to. One snapped across to another screen comes back at its
    /// old size, but in the middle of the screen it is on now.
    private static func restored(_ savedFrame: CGRect, in area: CGRect) -> CGRect {
        let isHere = area.contains(CGPoint(x: savedFrame.midX, y: savedFrame.midY))
        return isHere ? savedFrame : centred(savedFrame.size, in: area)
    }

    /// The screen a window is on: the one holding most of it, or failing that the nearest.
    static func screenIndex(for frame: CGRect, in screens: [CGRect]) -> Int {
        func overlap(_ screen: CGRect) -> CGFloat {
            let shared = screen.intersection(frame)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        func distance(_ screen: CGRect) -> CGFloat {
            hypot(screen.midX - frame.midX, screen.midY - frame.midY)
        }
        return screens.indices.max { a, b in
            let overlapA = overlap(screens[a])
            let overlapB = overlap(screens[b])
            return overlapA == overlapB ? distance(screens[a]) > distance(screens[b]) : overlapA < overlapB
        } ?? 0
    }

    /// The screen a window moves on to from `index` towards `side`, or nil if there is only
    /// the one. The screens are taken from left to right, and from the top down where they
    /// start level, and go round at the ends: so there is always a next one, however they
    /// are arranged, one above another included.
    static func neighbour(of index: Int, toThe side: SnapSide, in screens: [CGRect]) -> Int? {
        let order = screens.indices.sorted { (screens[$0].minX, screens[$0].minY) < (screens[$1].minX, screens[$1].minY) }
        guard order.count > 1, let place = order.firstIndex(of: index) else { return nil }
        return order[(place + (side == .left ? -1 : 1) + order.count) % order.count]
    }

    /// `size`, no bigger than `area`, in the middle of it.
    static func centred(_ size: CGSize, in area: CGRect) -> CGRect {
        let width = min(size.width, area.width)
        let height = min(size.height, area.height)
        return CGRect(
            x: (area.midX - width / 2).rounded(), y: (area.midY - height / 2).rounded(),
            width: width, height: height)
    }
}

/// Snaps the front window, and keeps each window's frame from before it was snapped so that
/// it can go back to it. `Snapping` decides both. When a window goes into half of a screen,
/// the snap assist offers the other half to the rest.
final class Snapper {
    private var savedFrames: [(window: AXUIElement, frame: CGRect)] = []
    private let assist: SnapAssist

    init(recents: RecentApps) {
        assist = SnapAssist(recents: recents)
        assist.onPick = { [weak self] candidate, space in self?.place(candidate, in: space) }
    }

    func snap(_ side: SnapSide) {
        moveFrontWindow { Snapping.move(side, frame: $0, screens: $1, savedFrame: $2) }
    }

    func fill() {
        moveFrontWindow(Snapping.fill)
    }

    /// Takes away the snap assist's offer, if it is making one.
    func dismissAssist() {
        assist.dismiss()
    }

    /// Moves the front window as `decide` says, given its frame, the screens and its saved frame.
    private func moveFrontWindow(_ decide: (CGRect, [CGRect], CGRect?) -> Snapping.Move?) {
        assist.dismiss()
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        // Full-screen windows and ones of a fixed size, like most dialogs, stay as they are.
        guard let window = appElement.element(kAXFocusedWindowAttribute),
              window.bool("AXFullScreen") != true,
              window.canSet(kAXSizeAttribute),
              let frame = window.frame
        else {
            NSSound.beep()
            return
        }
        guard let move = decide(frame, screens, savedFrame(of: window)) else { return }
        apply(move, to: window, of: appElement)
        if let space = move.spaceBeside { assist.offer(toFill: space, beside: window) }
    }

    /// Puts the window chosen in the snap assist into the space it was offered, and in front.
    private func place(_ candidate: SnapAssist.Candidate, in space: CGRect) {
        let window = candidate.window.element
        guard let frame = window.frame else { return }
        let move = Snapping.place(frame: frame, in: space, screens: screens, savedFrame: savedFrame(of: window))
        apply(move, to: window, of: AXUIElementCreateApplication(candidate.app.processIdentifier))
        AppWindow.focus(candidate.window, of: candidate.app)
    }

    /// The screens' usable areas, in Accessibility's coordinates.
    private var screens: [CGRect] {
        // NSScreen.screens[0] is always the main display, the one Accessibility measures from.
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        return NSScreen.screens.map { Snapping.accessibilityRect($0.visibleFrame, mainScreenHeight: mainHeight) }
    }

    private func savedFrame(of window: AXUIElement) -> CGRect? {
        savedFrames.first { CFEqual($0.window, window) }?.frame
    }

    private func apply(_ move: Snapping.Move, to window: AXUIElement, of appElement: AXUIElement) {
        savedFrames.removeAll { CFEqual($0.window, window) }
        if let savedFrame = move.savedFrame {
            savedFrames.append((window, savedFrame))
            // Windows that have since closed are never asked about again; keep only the latest.
            if savedFrames.count > 50 { savedFrames.removeFirst() }
        }

        // With "enhanced user interface" on (as screen readers and some window tools turn it
        // on), Chrome and Electron apps animate every frame change, and land in odd places.
        let enhancedUI = "AXEnhancedUserInterface"
        let isEnhanced = appElement.bool(enhancedUI) == true
        if isEnhanced { appElement.set(enhancedUI, kCFBooleanFalse) }
        window.setFrame(move.frame)
        if isEnhanced { appElement.set(enhancedUI, kCFBooleanTrue) }
    }
}
