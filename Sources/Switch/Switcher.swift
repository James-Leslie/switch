import AppKit

/// Which app, and which of its windows, the switcher has selected. Tab and ←/→ move between
/// apps, wrapping round at the ends; ↑/↓ move between the selected app's windows and stop at
/// the ends. Moving to another app selects its frontmost window.
struct SwitcherSelection: Equatable {
    /// How many windows each app has, in the order they're shown.
    let windowCounts: [Int]
    private(set) var app = 0
    private(set) var window = 0

    init(windowCounts: [Int]) {
        self.windowCounts = windowCounts
    }

    mutating func moveApp(by step: Int) {
        let count = windowCounts.count
        guard count > 0 else { return }
        app = ((app + step) % count + count) % count
        window = 0
    }

    mutating func moveWindow(by step: Int) {
        guard windowCounts.indices.contains(app) else { return }
        window = min(max(window + step, 0), max(windowCounts[app] - 1, 0))
    }

    mutating func select(app: Int, window: Int) {
        guard windowCounts.indices.contains(app) else { return }
        self.app = app
        self.window = min(max(window, 0), max(windowCounts[app] - 1, 0))
    }
}

/// ⌘-Tab, with windows. Takes the keyboard tap's commands, shows the panel, and brings the
/// chosen window forward.
final class Switcher {
    enum Command {
        case nextApp, previousApp, nextWindow, previousWindow, commit, cancel
    }

    /// An app as the switcher found it when it opened.
    private struct Entry {
        let app: NSRunningApplication
        let windows: [AppWindow]
    }

    /// Called when the switcher closes without the keyboard (a click picked something), so
    /// that the keyboard tap stops treating keys as the switcher's.
    var onClose: () -> Void = {}

    /// A quick ⌘Tab, let go within this time, switches without the panel ever appearing.
    private static let panelDelay: Duration = .milliseconds(120)

    private let recents: RecentApps
    private var entries: [Entry] = []
    private var selection: SwitcherSelection?
    private lazy var panel = SwitcherPanel { [weak self] app, window in self?.pick(app: app, window: window) }
    private var pendingPanel: Task<Void, Never>?

    init(recents: RecentApps) {
        self.recents = recents
    }

    func handle(_ command: Command) {
        if selection == nil {
            // Only Tab opens the switcher; anything else is a leftover from one just closed.
            guard command == .nextApp || command == .previousApp else { return }
            open()
        }
        guard selection != nil else { return }

        switch command {
        case .nextApp: selection?.moveApp(by: 1)
        case .previousApp: selection?.moveApp(by: -1)
        case .nextWindow, .previousWindow:
            selection?.moveWindow(by: command == .nextWindow ? 1 : -1)
            // Reaching for a window means choosing with care: no need to wait.
            showPanel()
        case .commit:
            commit()
            return
        case .cancel:
            close()
            return
        }
        if let selection { panel.update(selection) }
    }

    private func open() {
        entries = recents.apps.map { Entry(app: $0, windows: AppWindow.all(of: $0)) }
        guard !entries.isEmpty else { return }
        selection = SwitcherSelection(windowCounts: entries.map(\.windows.count))
        pendingPanel = Task { [weak self] in
            try? await Task.sleep(for: Self.panelDelay)
            guard !Task.isCancelled else { return }
            self?.showPanel()
        }
    }

    private func showPanel() {
        pendingPanel?.cancel()
        pendingPanel = nil
        guard let selection, !panel.isVisible else { return }
        let items = entries.map { entry in
            SwitcherView.Item(
                name: entry.app.localizedName ?? "",
                icon: entry.app.icon ?? NSWorkspace.shared.icon(for: .application),
                windows: entry.windows.map { .init(title: $0.title, isMinimized: $0.isMinimized) })
        }
        panel.present(items, selection: selection)
    }

    private func pick(app: Int, window: Int) {
        selection?.select(app: app, window: window)
        commit()
        onClose()
    }

    private func commit() {
        guard let selection, entries.indices.contains(selection.app) else {
            close()
            return
        }
        let entry = entries[selection.app]
        let window = entry.windows.indices.contains(selection.window) ? entry.windows[selection.window] : nil
        close()
        AppWindow.focus(window, of: entry.app)
    }

    private func close() {
        pendingPanel?.cancel()
        pendingPanel = nil
        panel.hide()
        selection = nil
        entries = []
    }
}
