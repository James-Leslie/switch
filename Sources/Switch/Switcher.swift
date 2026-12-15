import AppKit

/// Which app, and which of its windows, the switcher has selected. Tab and ←/→ move between
/// apps, and ↑/↓ go round the selected app's windows; both wrap at the ends. Moving to
/// another app selects its frontmost window.
struct SwitcherSelection: Equatable {
    /// How many windows each app has, in the order they're shown.
    private(set) var windowCounts: [Int]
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

    /// Finder is the one app that macOS's own switcher won't quit.
    private static func canQuit(_ app: NSRunningApplication) -> Bool {
        app.bundleIdentifier != "com.apple.finder"
    }

    /// Takes an app that has quit out of the row. The selection stays with the app it was on,
    /// or if that is the one that quit, moves to the app that takes its place.
    mutating func removeApp(at index: Int) {
        guard windowCounts.indices.contains(index) else { return }
        windowCounts.remove(at: index)
        if index < app {
            app -= 1
        } else if index == app {
            app = min(app, max(windowCounts.count - 1, 0))
            window = 0
            isChoosingWindow = false
        }
    }

    /// An app has closed or opened windows. If it's the selected app, the selection stays in
    /// the same place among them as far as it can, and with none left stops choosing.
    mutating func setWindowCount(_ count: Int, ofApp index: Int) {
        guard windowCounts.indices.contains(index) else { return }
        windowCounts[index] = count
        guard index == app else { return }
        window = min(window, max(count - 1, 0))
        if count == 0 { isChoosingWindow = false }
    }

    private static func wrapped(_ index: Int, count: Int) -> Int {
        (index % count + count) % count
    }
}

/// ⌘-Tab, with windows. Takes the keyboard's commands, shows the panel, and brings windows
/// forward: each as ↑ and ↓ reach it, and the app chosen when the switcher closes.
final class Switcher {
    enum Command {
        case nextApp, previousApp, nextWindow, previousWindow, commit, cancel
        /// Quits the selected app, or closes the window being previewed.
        case quit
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
    /// What was in front before ↑ or ↓ first brought a window forward, for Esc to go back to.
    private var origin: (app: NSRunningApplication, window: AppWindow?)?
    /// Hidden apps that were shown to bring a window of theirs forward, for Esc to hide again.
    private var revealed: [NSRunningApplication] = []

    init(recents: RecentApps) {
        self.recents = recents
        recents.onQuit = { [weak self] app in self?.remove(app) }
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
            bringSelectedWindowForward()
        case .quit:
            // The panel shows at once here too, so that it's plain what is going.
            showPanel()
            quit()
            return
        case .commit:
            commit()
            return
        case .cancel:
            let origin = origin
            let revealed = revealed
            close()
            // Back to how things were, if looking through windows has changed them.
            revealed.forEach { $0.hide() }
            if let origin { AppWindow.focus(origin.window, of: origin.app) }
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

        panel = panel ?? SwitcherPanel(
            onPickApp: { [weak self] app in
                self?.selection?.select(app: app)
                self?.commit()
            },
            onPickWindow: { [weak self] in self?.commit() })
        showRow()
    }

    /// Shows the row of apps as it now stands.
    private func showRow() {
        guard let selection, let windows else { return }
        let items = zip(apps, windows).map { app, windows in
            SwitcherView.Item(name: app.localizedName ?? "", icon: app.displayIcon, windowCount: windows.count,
                              canQuit: Self.canQuit(app))
        }
        panel?.present(items, selection: selection)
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

        let thumbnails = thumbnails
            ?? Thumbnails(fitting: PreviewView.pictureSize) { [weak self] in self?.showPreview() }
        self.thumbnails = thumbnails
        // All of the app's windows at once, so that going round them doesn't wait.
        thumbnails.load(appWindows.compactMap(\.id))

        let details = [
            appWindows.count > 1 ? "\(selection.window + 1) of \(appWindows.count)" : nil,
            window.isMinimized ? "Minimised" : nil,
        ]
        panel?.preview(WindowCard(
            title: window.title, detail: details.compactMap { $0 }.joined(separator: " · "),
            picture: window.id.flatMap { thumbnails.images[$0] }, icon: apps[selection.app].displayIcon))
    }

    /// Brings the selected window to the front while the switcher stays open, as ⌘` would, so
    /// that going round an app's windows shows each one for real.
    private func bringSelectedWindowForward() {
        guard let selection, selection.isChoosingWindow, let appWindows = windows?[selection.app],
              appWindows.indices.contains(selection.window)
        else { return }
        let window = appWindows[selection.window]
        // Not out of the Dock and back for every one passed: that waits until it is chosen.
        guard !window.isMinimized else { return }

        if origin == nil, let front = NSWorkspace.shared.frontmostApplication {
            origin = (front, AppWindow.focused(of: front))
            // The apps these windows belong to are only being looked at.
            recents.isPaused = true
        }
        let app = apps[selection.app]
        if app.isHidden, !revealed.contains(app) { revealed.append(app) }
        AppWindow.focus(window, of: app)
    }

    /// Closes the window being previewed, or with none, quits the selected app. Either may
    /// stop to ask about unsaved changes, so the row only changes once something has gone.
    private func quit() {
        guard let selection else { return }
        let app = apps[selection.app]
        guard selection.isChoosingWindow, let appWindows = windows?[selection.app],
              appWindows.indices.contains(selection.window)
        else {
            if Self.canQuit(app) { app.terminate() }
            return
        }
        let window = appWindows[selection.window]
        window.close()
        // Nothing says when a window has closed, so the app's windows are looked at again
        // until this one is no longer among them, and for no more than a second.
        Task { [weak self] in
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(50))
                guard let self, self.windows != nil, let index = self.apps.firstIndex(of: app) else { return }
                let remaining = AppWindow.all(of: app)
                guard !remaining.contains(where: { $0.isSame(as: window) }) else { continue }
                // In the order they were in here: the app lists them front to back, which
                // bringing them forward has changed.
                let earlier = self.windows?[index] ?? []
                self.windows?[index] = Self.keepingOrder(of: earlier, in: remaining) { $0.isSame(as: $1) }
                self.selection?.setWindowCount(remaining.count, ofApp: index)
                self.showRow()
                self.showPreview()
                self.bringSelectedWindowForward()
                return
            }
        }
    }

    /// Finder is the one app that macOS's own switcher won't quit.
    private static func canQuit(_ app: NSRunningApplication) -> Bool {
        app.bundleIdentifier != "com.apple.finder"
    }

    /// Takes an app that has quit out of the row, if the switcher is open.
    private func remove(_ app: NSRunningApplication) {
        guard let index = apps.firstIndex(of: app) else { return }
        apps.remove(at: index)
        windows?.remove(at: index)
        selection?.removeApp(at: index)
        guard !apps.isEmpty else {
            close()
            return
        }
        showRow()
        showPreview()
    }

    private func commit() {
        guard let selection else { return }
        let app = apps[selection.app]
        // After a quick ⌘Tab the panel never appeared, and this app's windows are all it takes.
        let appWindows = windows?[selection.app] ?? AppWindow.all(of: app)
        let window = appWindows.indices.contains(selection.window) ? appWindows[selection.window] : nil
        let wasBroughtForward = origin != nil
        close()
        // Said outright: an app already brought forward to be looked at isn't reported again.
        if wasBroughtForward { recents.use(app) }
        AppWindow.focus(window, of: app)
    }

    /// `fresh` in the order its members have in `earlier`, with any that are new after them.
    static func keepingOrder<T>(of earlier: [T], in fresh: [T], same: (T, T) -> Bool) -> [T] {
        let kept = earlier.compactMap { old in fresh.first { same($0, old) } }
        return kept + fresh.filter { new in !earlier.contains { same($0, new) } }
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
        origin = nil
        revealed = []
        recents.isPaused = false
        onOpenChange(false)
    }
}
