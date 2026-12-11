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
        select(app: app, window: window + step)
    }

    mutating func select(app: Int, window: Int) {
        guard windowCounts.indices.contains(app) else { return }
        self.app = app
        self.window = min(max(window, 0), max(windowCounts[app] - 1, 0))
    }
}

/// ⌘-Tab, with windows. Takes the keyboard's commands, shows the panel, and brings the
/// chosen window forward.
final class Switcher {
    enum Command {
        case nextApp, previousApp, nextWindow, previousWindow, commit, cancel
    }

    /// Called when the switcher opens and when it closes, however it closes.
    var onOpenChange: (_ isOpen: Bool) -> Void = { _ in }

    /// A quick ⌘Tab, let go within this time, switches without the panel ever appearing.
    private static let panelDelay: Duration = .milliseconds(120)

    private let recents: RecentApps
    /// The apps on offer while the switcher is open, most recent first.
    private var apps: [NSRunningApplication] = []
    /// Each app's windows, from when the panel appears. Asking every app takes a moment, and
    /// a quick ⌘Tab only needs the windows of the app it lands on.
    private var windows: [[AppWindow]]?
    private var selection: SwitcherSelection?
    private var panel: SwitcherPanel?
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
            // Reaching for a window means choosing with care: no need to wait.
            showPanel()
            selection?.moveWindow(by: command == .nextWindow ? 1 : -1)
        case .commit:
            commit()
            return
        case .cancel:
            close()
            return
        }
        if let selection { panel?.update(selection) }
    }

    private func open() {
        apps = recents.apps
        guard !apps.isEmpty else { return }
        selection = SwitcherSelection(windowCounts: Array(repeating: 0, count: apps.count))
        onOpenChange(true)
        pendingPanel = Task { [weak self] in
            try? await Task.sleep(for: Self.panelDelay)
            guard !Task.isCancelled else { return }
            self?.showPanel()
        }
    }

    /// Finds every app's windows and shows the panel, unless it is showing already.
    private func showPanel() {
        pendingPanel?.cancel()
        pendingPanel = nil
        guard windows == nil, let app = selection?.app else { return }

        let windows = apps.map(AppWindow.all(of:))
        self.windows = windows
        // The same app stays selected, now with its windows to move among.
        var selection = SwitcherSelection(windowCounts: windows.map(\.count))
        selection.select(app: app, window: 0)
        self.selection = selection

        let items = zip(apps, windows).map { app, windows in
            SwitcherView.Item(
                name: app.localizedName ?? "",
                icon: app.icon ?? NSWorkspace.shared.icon(for: .application),
                windows: windows.map { .init(title: $0.title, isMinimized: $0.isMinimized) })
        }
        let panel = panel ?? SwitcherPanel { [weak self] app, window in self?.pick(app: app, window: window) }
        self.panel = panel
        panel.present(items, selection: selection)
    }

    private func pick(app: Int, window: Int) {
        selection?.select(app: app, window: window)
        commit()
    }

    private func commit() {
        guard let selection else { return }
        let app = apps[selection.app]
        // After a quick ⌘Tab the panel never appeared, and this app's windows are all it takes.
        let appWindows = windows?[selection.app] ?? AppWindow.all(of: app)
        let window = appWindows.indices.contains(selection.window) ? appWindows[selection.window] : nil
        close()
        AppWindow.focus(window, of: app)
    }

    private func close() {
        guard selection != nil else { return }
        pendingPanel?.cancel()
        pendingPanel = nil
        panel?.hide()
        selection = nil
        apps = []
        windows = nil
        onOpenChange(false)
    }
}
