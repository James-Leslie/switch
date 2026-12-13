import AppKit
import ServiceManagement

@main
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var switcher: Switcher!
    private var shortcuts: Shortcuts!

    private var statusLine: NSMenuItem!
    private var allowItem: NSMenuItem!
    private var allowPreviewsItem: NSMenuItem!
    private var loginItem: NSMenuItem!

    private var signalSources: [any DispatchSourceSignal] = []

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One Switch is enough: two would fight over every key.
        if let bundleID = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
               .contains(where: { $0 != .current }) {
            NSLog("Switch is already running; quitting this copy")
            NSApp.terminate(nil)
            return
        }

        Accessibility.limitWaiting()
        switcher = Switcher(recents: RecentApps())
        shortcuts = Shortcuts { [weak self] action in self?.perform(action) }
        switcher.onOpenChange = { [weak self] isOpen in self?.shortcuts.isSwitching = isOpen }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = StatusIcon.make()
        statusItem.menu = makeStatusMenu()

        restoreNativeSwitcherOnSignals()
        enableStartAtLoginOnFirstRun()

        if !Accessibility.isTrusted {
            // Switch can't take ⌘Tab over yet. If an earlier copy crashed with macOS's own
            // switcher turned off, this hands it back.
            NativeCommandTab.setEnabled(true)
            Accessibility.requestTrust()
        }
        checkPermission()
        // The permission can be granted, or taken away, at any time in System Settings.
        let timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPermission() }
        }
        timer.tolerance = 1
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopShortcuts()
    }

    // MARK: Keys

    private func perform(_ action: Shortcuts.Action) {
        switch action {
        case .switcher(let command): switcher.handle(command)
        case .nothing: break
        }
    }

    /// Holds the shortcuts while Switch has the Accessibility permission, which it needs to
    /// see windows and bring them forward. Without it they'd do nothing, so macOS's own ⌘-Tab stays.
    private func checkPermission() {
        if Accessibility.isTrusted {
            shortcuts.start()
        } else {
            stopShortcuts()
        }
    }

    /// Does nothing in a second copy, which quits before it has any shortcuts, on finding
    /// Switch already running.
    private func stopShortcuts() {
        switcher?.handle(.cancel)
        shortcuts?.stop()
    }

    /// `make stop`, `kill` and logging out all end an app with a signal, which skips
    /// `applicationWillTerminate`. Turned into an ordinary quit, so that macOS's own ⌘-Tab is
    /// always handed back.
    private func restoreNativeSwitcherOnSignals() {
        for signalNumber in [SIGTERM, SIGINT, SIGHUP] {
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    // MARK: Menu

    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self

        statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        allowItem = item("Allow Accessibility…", symbol: "lock.open", action: #selector(allowAccessibility))
        menu.addItem(allowItem)
        allowPreviewsItem = item(
            "Allow Window Previews…", symbol: "macwindow.on.rectangle", action: #selector(allowWindowPreviews))
        menu.addItem(allowPreviewsItem)

        menu.addItem(.separator())
        loginItem = item("Start at Login", symbol: nil, action: #selector(toggleStartAtLogin))
        menu.addItem(loginItem)
        let quit = item("Quit Switch", symbol: nil, action: #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let isOn = shortcuts.isRunning
        statusLine.title = isOn ? "Switch is on" : "Switch needs the Accessibility permission"
        allowItem.isHidden = isOn
        // One thing to allow at a time.
        allowPreviewsItem.isHidden = !isOn || ScreenRecording.isAllowed
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    private func item(_ title: String, symbol: String?, action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        if let symbol {
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        return item
    }

    @objc private func allowAccessibility() {
        Accessibility.requestTrust()
        Accessibility.openSettings()
    }

    /// The switcher's preview shows a picture of each window, which is Screen Recording to
    /// macOS. Once it's allowed, macOS offers to reopen Switch, which is when it takes effect.
    @objc private func allowWindowPreviews() {
        ScreenRecording.request()
        ScreenRecording.openSettings()
    }

    // MARK: Login and quitting

    /// Switch is meant to start at login, so it registers itself the first time it runs from
    /// an Applications folder. After that, the menu item is the only thing that changes it.
    private func enableStartAtLoginOnFirstRun() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "DidSetUpStartAtLogin"),
              Bundle.main.bundlePath.contains("/Applications/")
        else { return }
        defaults.set(true, forKey: "DidSetUpStartAtLogin")
        do {
            try SMAppService.mainApp.register()
        } catch {
            NSLog("Switch: couldn't turn on Start at Login: \(error.localizedDescription)")
        }
    }

    @objc private func toggleStartAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Switch: couldn't change Start at Login: \(error.localizedDescription)")
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
