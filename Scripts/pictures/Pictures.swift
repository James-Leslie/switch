import AppKit

// The README's animation, docs/switching.gif. It runs Switch's own code: the real switcher
// views are drawn as the real selection moves.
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
    }

    /// ⌘Tab to Mail, Tab on to Browser, ↓ twice to its third window, each coming to the front
    /// as it is reached, and let go.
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
        // ↓ brings each window to the front as it is reached.
        for rest in [0.7, 1.1] {
            selection.moveWindow(by: 1)
            let reached = apps[selection.app].windows[selection.window]
            windows.append(windows.remove(at: windows.firstIndex { $0.title == reached }!))
            press("↓", thenRestFor: rest)
        }

        // Letting go of ⌘ stays with the window in front.
        frames.append((Stage.picture(windows: windows), 2.4))
        return frames
    }
}
