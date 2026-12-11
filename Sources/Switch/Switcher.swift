import AppKit

/// Which app, and which of its windows, the switcher has selected. Tab and ←/→ move between
/// apps, and ↑/↓ go round the selected app's windows; both wrap at the ends. Moving to
/// another app selects its frontmost window.
struct SwitcherSelection: Equatable {
    /// How many windows each app has, in the order they're shown.
    let windowCounts: [Int]
    private(set) var app = 0
    private(set) var window = 0
    /// Whether ↑ or ↓ has been pressed on this app: its windows are being gone through, and
    /// the one selected is previewed.
    private(set) var isChoosingWindow = false

    init(windowCounts: [Int]) {
        self.windowCounts = windowCounts
    }

    mutating func moveApp(by step: Int) {
        guard !windowCounts.isEmpty else { return }
        select(app: Self.wrapped(app + step, count: windowCounts.count))
    }

    mutating func moveWindow(by step: Int) {
        guard windowCounts.indices.contains(app), windowCounts[app] > 0 else { return }
        window = Self.wrapped(window + step, count: windowCounts[app])
        isChoosingWindow = true
    }

    mutating func select(app: Int) {
        guard windowCounts.indices.contains(app) else { return }
        self.app = app
        window = 0
        isChoosingWindow = false
    }

    private static func wrapped(_ index: Int, count: Int) -> Int {
        (index % count + count) % count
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
    /// Pictures of windows for the preview, from the first time one is wanted.
    private var thumbnails: Thumbnails?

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
        showPreview()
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
        // The same app stays selected, now with its windows to go round.
        var selection = SwitcherSelection(windowCounts: windows.map(\.count))
        selection.select(app: app)
        self.selection = selection

        let items = zip(apps, windows).map { app, windows in
            SwitcherView.Item(name: app.localizedName ?? "", icon: icon(of: app), windowCount: windows.count)
        }
        let panel = panel ?? SwitcherPanel(
            onPickApp: { [weak self] app in
                self?.selection?.select(app: app)
                self?.commit()
            },
            onPickWindow: { [weak self] in self?.commit() })
        self.panel = panel
        panel.present(items, selection: selection)
    }

    /// Shows the selected window in the preview while windows are being chosen between, and
    /// otherwise takes the preview away.
    private func showPreview() {
        guard let selection, selection.isChoosingWindow, let windows,
              windows[selection.app].indices.contains(selection.window)
        else {
            panel?.preview(nil)
            return
        }
        let appWindows = windows[selection.app]
        let window = appWindows[selection.window]

        if thumbnails == nil {
            // The first preview is when macOS asks whether Switch may picture windows.
            if !ScreenRecording.isAllowed { ScreenRecording.request() }
            thumbnails = Thumbnails(fitting: PreviewView.pictureSize) { [weak self] in self?.showPreview() }
        }
        // All of the app's windows at once, so that going round them doesn't wait.
        thumbnails?.load(appWindows.compactMap(\.id))

        panel?.preview(.init(
            title: window.title, isMinimized: window.isMinimized,
            position: selection.window + 1, count: appWindows.count,
            picture: window.id.flatMap { thumbnails?.images[$0] }, icon: icon(of: apps[selection.app])))
    }

    private func icon(of app: NSRunningApplication) -> NSImage {
        app.icon ?? NSWorkspace.shared.icon(for: .application)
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
        thumbnails = nil
        onOpenChange(false)
    }
}
