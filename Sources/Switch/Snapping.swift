import AppKit

enum SnapSide {
    case left, right

    var opposite: SnapSide { self == .left ? .right : .left }
}

/// Which keys snap windows. ⌘← and ⌘→ are the default, as asked, but in text they also move
/// to the start and end of a line, so ⌃⌥← and ⌃⌥→ are offered instead.
enum SnapKeys: String, CaseIterable {
    case command, controlOption

    var flags: CGEventFlags {
        switch self {
        case .command: [.maskCommand]
        case .controlOption: [.maskControl, .maskAlternate]
        }
    }

    var menuModifierMask: NSEvent.ModifierFlags {
        switch self {
        case .command: [.command]
        case .controlOption: [.control, .option]
        }
    }

    var title: String {
        switch self {
        case .command: "⌘← and ⌘→"
        case .controlOption: "⌃⌥← and ⌃⌥→"
        }
    }

    static var current: SnapKeys {
        get { UserDefaults.standard.string(forKey: "SnapKeys").flatMap(SnapKeys.init(rawValue:)) ?? .command }
        set { UserDefaults.standard.set(newValue == .command ? nil : newValue.rawValue, forKey: "SnapKeys") }
    }
}

/// Where a snap sends a window, worked out the way Windows does it. All rectangles are in
/// Accessibility's coordinates: from the top-left of the main display, y growing downward.
enum Snapping {
    /// A screen's area turned from AppKit's coordinates (bottom-left of the main display, y
    /// up) into Accessibility's.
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

    /// Whether a window sits in either half of any of `screens`.
    static func isSnapped(_ frame: CGRect, on screens: [CGRect]) -> Bool {
        screens.contains { isSnapped(frame, to: half(.left, of: $0)) || isSnapped(frame, to: half(.right, of: $0)) }
    }

    /// Where a snap towards `side` sends a window at `frame`, or nil to leave it where it is.
    ///
    /// - In neither half, it goes to that half of its screen.
    /// - In the other half, it goes back to `savedFrame`, the frame it had before it was
    ///   snapped (or, with none, to this half).
    /// - Already in that half, it moves on to the far half of the next screen that way, if
    ///   there is one.
    ///
    /// `screens` are the screens' usable areas, without the menu bar and Dock.
    static func target(_ side: SnapSide, frame: CGRect, screens: [CGRect], savedFrame: CGRect?) -> CGRect? {
        guard !screens.isEmpty else { return nil }
        let index = screenIndex(for: frame, in: screens)
        let area = screens[index]

        if isSnapped(frame, to: half(side.opposite, of: area)) {
            guard let savedFrame else { return half(side, of: area) }
            // A window snapped across to another screen comes back at its old size, but here.
            return area.contains(CGPoint(x: savedFrame.midX, y: savedFrame.midY))
                ? savedFrame : centred(savedFrame.size, in: area)
        }
        if isSnapped(frame, to: half(side, of: area)) {
            guard let next = neighbour(of: index, toThe: side, in: screens) else { return nil }
            return half(side.opposite, of: screens[next])
        }
        return half(side, of: area)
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

    /// The nearest screen beside `index` towards `side` that it shares some height with.
    static func neighbour(of index: Int, toThe side: SnapSide, in screens: [CGRect]) -> Int? {
        let area = screens[index]
        return screens.indices
            .filter { other in
                let screen = screens[other]
                let isBeside = side == .left ? screen.midX < area.minX : screen.midX > area.maxX
                return other != index && isBeside && screen.minY < area.maxY && screen.maxY > area.minY
            }
            .min { abs(screens[$0].midX - area.midX) < abs(screens[$1].midX - area.midX) }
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

/// Snaps the front window, and remembers each window's frame from before it was snapped so
/// that it can go back to it.
final class Snapper {
    private var savedFrames: [(window: AXUIElement, frame: CGRect)] = []

    func snap(_ side: SnapSide) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = appElement.element(kAXFocusedWindowAttribute),
              window.bool("AXFullScreen") != true,
              let frame = window.frame
        else {
            NSSound.beep()
            return
        }

        // NSScreen.screens[0] is always the main display, the one Accessibility measures from.
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let screens = NSScreen.screens.map { Snapping.accessibilityRect($0.visibleFrame, mainScreenHeight: mainHeight) }
        let saved = savedFrames.first { CFEqual($0.window, window) }?.frame
        guard let target = Snapping.target(side, frame: frame, screens: screens, savedFrame: saved) else { return }

        if !Snapping.isSnapped(frame, on: screens) {
            remember(frame, for: window)
        } else if !Snapping.isSnapped(target, on: screens) {
            forget(window)
        }

        // With "enhanced user interface" on (as screen readers and some window tools turn it
        // on), Chrome and Electron apps animate every frame change, and land in odd places.
        let enhanced = appElement.bool("AXEnhancedUserInterface") == true
        if enhanced { appElement.set("AXEnhancedUserInterface", kCFBooleanFalse) }
        window.setFrame(target)
        if enhanced { appElement.set("AXEnhancedUserInterface", kCFBooleanTrue) }
    }

    private func remember(_ frame: CGRect, for window: AXUIElement) {
        forget(window)
        savedFrames.append((window, frame))
        // Windows that have since closed are never asked about again; keep only the latest.
        if savedFrames.count > 50 { savedFrames.removeFirst() }
    }

    private func forget(_ window: AXUIElement) {
        savedFrames.removeAll { CFEqual($0.window, window) }
    }
}
