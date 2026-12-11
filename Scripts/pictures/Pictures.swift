import AppKit

// The README's two animations, docs/switching.gif and docs/snapping.gif. Both run Switch's
// own code: the first draws the real switcher views as the real selection moves, the second
// moves a window where the real snapping rules send it.
//
//   pictures <folder to write into>
@main struct Pictures {
    static let writer = Stage.App("Writer", symbol: "text.alignleft", color: .systemOrange)
    static let mail = Stage.App("Mail", symbol: "envelope.fill", color: .systemBlue)
    static let browser = Stage.App("Browser", symbol: "globe", color: .systemIndigo)
    static let charts = Stage.App("Charts", symbol: "chart.bar.fill", color: .systemGreen)
    static let music = Stage.App("Music", symbol: "music.note", color: .systemPink)

    static func main() {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        Stage.writeGIF(switching(), to: folder.appendingPathComponent("switching.gif"))
        Stage.writeGIF(snapping(), to: folder.appendingPathComponent("snapping.gif"))
    }

    /// ⌘Tab to Mail, Tab on to Browser, ↓ twice to its third window, and let go.
    static func switching() -> [Stage.Frame] {
        // Back to front. Browser's three windows are the ones to choose between.
        var windows = [
            Stage.Window(app: browser, title: "Places to stay", frame: CGRect(x: 540, y: 60, width: 320, height: 290)),
            Stage.Window(app: browser, title: "Weather this week", frame: CGRect(x: 490, y: 140, width: 320, height: 290)),
            Stage.Window(app: browser, title: "Train times", frame: CGRect(x: 440, y: 220, width: 320, height: 290)),
            Stage.Window(app: mail, title: "Inbox", frame: CGRect(x: 40, y: 376, width: 330, height: 170)),
            Stage.Window(app: writer, title: "Trip notes", frame: CGRect(x: 70, y: 60, width: 400, height: 290)),
        ]
        // The switcher's row: apps most recent first, each app's windows front to back.
        let apps: [(app: Stage.App, windows: [String])] = [
            (writer, ["Trip notes"]), (mail, ["Inbox"]),
            (browser, ["Train times", "Weather this week", "Places to stay"]),
            (charts, ["Budget", "Savings"]), (music, ["Library"]),
        ]
        let items = apps.map { SwitcherView.Item(name: $0.app.name, icon: $0.app.icon, windowCount: $0.windows.count) }
        var selection = SwitcherSelection(windowCounts: items.map(\.windowCount))
        let view = SwitcherView()
        let panelSize = view.load(items, selection: selection, maxWidth: Stage.size.width - 80)
        view.frame = CGRect(origin: .zero, size: panelSize)
        let panel = CGRect(
            x: (Stage.size.width - panelSize.width) / 2, y: 110, width: panelSize.width, height: panelSize.height)
        let previewView = PreviewView()
        previewView.frame = CGRect(origin: .zero, size: PreviewView.size)

        var frames: [Stage.Frame] = []
        /// The switcher as it now stands, with `key` pressed and then let go while ⌘ stays down.
        func press(_ key: String, thenRestFor rest: Double) {
            view.selection = selection
            // Where the preview goes while a window is being chosen: under the selected app.
            var preview: CGRect?
            if selection.isChoosingWindow {
                let title = apps[selection.app].windows[selection.window]
                previewView.content = .init(
                    title: title, isMinimized: false, position: selection.window + 1, count: apps[selection.app].windows.count,
                    picture: Stage.thumbnail(of: windows.first { $0.title == title }!), icon: apps[selection.app].app.icon)
                preview = CGRect(
                    origin: CGPoint(x: panel.minX + view.selectedTileMidX - PreviewView.size.width / 2,
                                    y: panel.maxY + SwitcherPanel.previewGap),
                    size: PreviewView.size)
            }
            for (isPressed, seconds) in [(true, 0.22), (false, rest)] {
                let image = Stage.picture(windows: windows, keys: [("⌘", false), (key, isPressed)]) { desktop in
                    Stage.drawGlassPanel(over: desktop, in: panel, cornerRadius: SwitcherPanel.cornerRadius) {
                        view.draw(view.bounds)
                    }
                    guard let preview else { return }
                    Stage.drawGlassPanel(over: desktop, in: preview, cornerRadius: SwitcherPanel.previewCornerRadius) {
                        previewView.draw(previewView.bounds)
                    }
                }
                frames.append((image, seconds))
            }
        }

        frames.append((Stage.picture(windows: windows), 1.0))
        frames.append((Stage.picture(windows: windows, keys: [("⌘", true)]), 0.3))
        selection.moveApp(by: 1)
        press("tab", thenRestFor: 0.5)
        selection.moveApp(by: 1)
        press("tab", thenRestFor: 0.8)
        selection.moveWindow(by: 1)
        press("↓", thenRestFor: 0.4)
        selection.moveWindow(by: 1)
        press("↓", thenRestFor: 0.9)

        // Letting go of ⌘ brings the chosen window to the front.
        let chosen = apps[selection.app].windows[selection.window]
        windows.append(windows.remove(at: windows.firstIndex { $0.title == chosen }!))
        frames.append((Stage.picture(windows: windows), 2.4))
        return frames
    }

    /// ⌘← to the left half and ⌘→ back out, ⌘→ to the right half and ⌘← back out, then ⌘↑ to
    /// fill the screen and ⌘↑ back out.
    static func snapping() -> [Stage.Frame] {
        let behind = Stage.Window(app: mail, title: "Inbox", frame: CGRect(x: 500, y: 250, width: 340, height: 270))
        var window = Stage.Window(app: writer, title: "Trip notes", frame: CGRect(x: 230, y: 110, width: 420, height: 320))
        var savedFrame: CGRect?
        var frames: [Stage.Frame] = [(Stage.picture(windows: [behind, window]), 1.0)]

        let sides: [(side: SnapSide?, arrow: String)] = [
            (.left, "←"), (.right, "→"), (.right, "→"), (.left, "←"), (nil, "↑"), (nil, "↑"),
        ]
        for (side, arrow) in sides {
            frames.append((Stage.picture(windows: [behind, window], keys: [("⌘", true)]), 0.3))
            let screens = [Stage.usableArea]
            let decided = if let side {
                Snapping.move(side, frame: window.frame, screens: screens, savedFrame: savedFrame)
            } else {
                Snapping.fill(frame: window.frame, screens: screens, savedFrame: savedFrame)
            }
            guard let move = decided else { continue }
            savedFrame = move.savedFrame
            // Real windows jump; here they glide for a moment, so the eye can follow.
            let from = window.frame
            let steps = 5
            for step in 1...steps {
                let t = CGFloat(step) / CGFloat(steps)
                let eased = t * t * (3 - 2 * t)
                func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat { (a + (b - a) * eased).rounded() }
                window.frame = CGRect(
                    x: between(from.minX, move.frame.minX), y: between(from.minY, move.frame.minY),
                    width: between(from.width, move.frame.width), height: between(from.height, move.frame.height))
                let keys = [("⌘", false), (arrow, step < steps)]
                frames.append((Stage.picture(windows: [behind, window], keys: keys), step < steps ? 0.035 : 1.2))
            }
        }
        frames[frames.count - 1].seconds = 2.0
        return frames
    }
}
