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
                previewView.card = WindowCard(
                    title: title, detail: "\(selection.window + 1) of \(apps[selection.app].windows.count)",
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

    /// ⌃⌥← puts Trip notes in the left half, and Inbox is offered the right: Return takes it.
    /// ⌃⌥← brings Inbox back out, then ⌃⌥↑ fills the screen with it and ⌃⌥↑ again puts it back.
    static func snapping() -> [Stage.Frame] {
        // Back to front.
        var windows = [
            Stage.Window(app: mail, title: "Inbox", frame: CGRect(x: 500, y: 250, width: 340, height: 270)),
            Stage.Window(app: writer, title: "Trip notes", frame: CGRect(x: 230, y: 110, width: 420, height: 320)),
        ]
        var front: Stage.Window { windows[windows.count - 1] }
        let screens = [Stage.usableArea]
        var savedFrames: [String: CGRect] = [:]
        var frames: [Stage.Frame] = [(Stage.picture(windows: windows), 1.0)]

        func holdModifiers() {
            frames.append((Stage.picture(windows: windows, keys: [("⌃", true), ("⌥", true)]), 0.3))
        }
        func snapKeys(_ arrow: String) -> (Bool) -> [Stage.Key] {
            { isPressed in [("⌃", false), ("⌥", false), (arrow, isPressed)] }
        }
        /// Moves the front window as `move` says, with `keys` showing a key going down as it
        /// sets off. Real windows jump; here they glide for a moment, so the eye can follow.
        func play(_ move: Snapping.Move, keys: (_ isPressed: Bool) -> [Stage.Key]) {
            let index = windows.count - 1
            savedFrames[front.title] = move.savedFrame
            let from = front.frame
            let steps = 5
            for step in 1...steps {
                let t = CGFloat(step) / CGFloat(steps)
                let eased = t * t * (3 - 2 * t)
                func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat { (a + (b - a) * eased).rounded() }
                windows[index].frame = CGRect(
                    x: between(from.minX, move.frame.minX), y: between(from.minY, move.frame.minY),
                    width: between(from.width, move.frame.width), height: between(from.height, move.frame.height))
                frames.append((Stage.picture(windows: windows, keys: keys(step < steps)), step < steps ? 0.035 : 1.2))
            }
        }

        // ⌃⌥←: Trip notes goes to the left half, which leaves the right half to offer.
        holdModifiers()
        let left = Snapping.move(.left, frame: front.frame, screens: screens, savedFrame: nil)!
        play(left, keys: snapKeys("←"))
        frames[frames.count - 1].seconds = 0.4

        // The snap assist, in that space, offering the one other window.
        let space = left.spaceBeside!
        let inbox = windows[0]
        let assist = SnapAssistView()
        let size = assist.load(
            [WindowCard(title: inbox.title, detail: inbox.app.name, picture: Stage.thumbnail(of: inbox), icon: inbox.app.icon)],
            columns: 1)
        assist.frame = CGRect(origin: .zero, size: size)
        for (keys, seconds) in [([], 1.3), ([("return", true)], 0.22)] as [([Stage.Key], Double)] {
            let image = Stage.picture(windows: windows, keys: keys) { desktop in
                Stage.drawGlassPanel(over: desktop, in: Snapping.centred(size, in: space), cornerRadius: SwitcherPanel.cornerRadius) {
                    assist.draw(assist.bounds)
                }
            }
            frames.append((image, seconds))
        }

        // Return: Inbox comes forward and takes the space.
        windows.append(windows.remove(at: 0))
        play(Snapping.place(frame: front.frame, in: space, screens: screens, savedFrame: nil)) { [("return", $0)] }

        // ⌃⌥← brings Inbox back out. ⌃⌥↑ fills the screen with it, and ⌃⌥↑ again puts it back.
        for arrow in ["←", "↑", "↑"] {
            holdModifiers()
            let saved = savedFrames[front.title]
            let move = arrow == "←"
                ? Snapping.move(.left, frame: front.frame, screens: screens, savedFrame: saved)
                : Snapping.fill(frame: front.frame, screens: screens, savedFrame: saved)
            play(move!, keys: snapKeys(arrow))
        }
        frames[frames.count - 1].seconds = 2.0
        return frames
    }
}
