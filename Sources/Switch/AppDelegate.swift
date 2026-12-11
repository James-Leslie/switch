import AppKit
import ServiceManagement

@main
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private var statusItem: NSStatusItem!
    private var switcher: Switcher!
    private var tap: KeyboardTap!
    private let snapper = Snapper()

    private var statusLine: NSMenuItem!
    private var allowItem: NSMenuItem!
    private var snapItems: [(side: SnapSide, item: NSMenuItem)] = []
    private var snapKeyItems: [(keys: SnapKeys, item: NSMenuItem)] = []
    private var loginItem: NSMenuItem!

    private var signalSources: [any DispatchSourceSignal] = []
    private var permissionTimer: Timer?
    private var didLogTapFailure = false

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--preview"), arguments.indices.contains(flag + 1) {
            writePreview(to: URL(fileURLWithPath: arguments[flag + 1]))
            NSApp.terminate(nil)
            return
        }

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
        tap = KeyboardTap { [weak self] action in self?.perform(action) }
        switcher.onClose = { [weak self] in self?.tap.isSwitching = false }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "Switch")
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
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPermission() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopTap()
    }

    // MARK: Keys

    private func perform(_ action: KeyboardTap.Action) {
        switch action {
        case .switcher(let command): switcher.handle(command)
        case .snap(let side): snapper.snap(side)
        }
    }

    /// Runs the keyboard tap while Switch has the Accessibility permission, and only then
    /// takes ⌘Tab from macOS: without the permission, the native switcher stays.
    private func checkPermission() {
        let isTrusted = Accessibility.isTrusted
        if isTrusted, !tap.isRunning {
            if tap.start() {
                NativeCommandTab.setEnabled(false)
                didLogTapFailure = false
            } else if !didLogTapFailure {
                didLogTapFailure = true
                NSLog("Switch: couldn't watch the keyboard, though it has the Accessibility permission")
            }
        } else if !isTrusted, tap.isRunning {
            stopTap()
        }
    }

    /// Only a copy that took ⌘Tab hands it back. A second copy, which quits as soon as it
    /// finds the first, must not turn macOS's switcher on underneath it.
    private func stopTap() {
        guard let tap, tap.isRunning else { return }
        tap.stop()
        switcher.handle(.cancel)
        NativeCommandTab.setEnabled(true)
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

        menu.addItem(.separator())
        for (side, title, symbol, key) in [
            (SnapSide.left, "Snap Window Left", "rectangle.lefthalf.filled", NSLeftArrowFunctionKey),
            (SnapSide.right, "Snap Window Right", "rectangle.righthalf.filled", NSRightArrowFunctionKey),
        ] {
            let snap = item(title, symbol: symbol, action: #selector(snapFromMenu(_:)))
            snap.keyEquivalent = String(Character(UnicodeScalar(key)!))
            snapItems.append((side, snap))
            menu.addItem(snap)
        }
        let keys = item("Snap Shortcuts", symbol: "keyboard", action: nil)
        let keysMenu = NSMenu()
        for option in SnapKeys.allCases {
            let choice = item(option.title, symbol: nil, action: #selector(chooseSnapKeys(_:)))
            snapKeyItems.append((option, choice))
            keysMenu.addItem(choice)
        }
        keys.submenu = keysMenu
        menu.addItem(keys)

        menu.addItem(.separator())
        loginItem = item("Start at Login", symbol: nil, action: #selector(toggleStartAtLogin))
        menu.addItem(loginItem)
        let quit = item("Quit Switch", symbol: nil, action: #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let isOn = tap.isRunning
        statusLine.title = isOn ? "Switch is on" : "Switch needs the Accessibility permission"
        allowItem.isHidden = isOn
        for (_, item) in snapItems {
            item.keyEquivalentModifierMask = tap.snapKeys.menuModifierMask
        }
        for (keys, item) in snapKeyItems {
            item.state = keys == tap.snapKeys ? .on : .off
        }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    /// Snapping moves another app's window, which takes the permission.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        snapItems.contains { $0.item === menuItem } ? tap.isRunning : true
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

    /// The menu bar icon's menu doesn't take focus from the app in front, so its window is
    /// still the focused one.
    @objc private func snapFromMenu(_ sender: NSMenuItem) {
        guard let side = snapItems.first(where: { $0.item === sender })?.side else { return }
        snapper.snap(side)
    }

    @objc private func chooseSnapKeys(_ sender: NSMenuItem) {
        guard let keys = snapKeyItems.first(where: { $0.item === sender })?.keys else { return }
        SnapKeys.current = keys
        tap.snapKeys = keys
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

    // MARK: Preview

    /// Draws the switcher with made-up windows for a few of macOS's own apps.
    private func writePreview(to url: URL) {
        func icon(_ name: String) -> NSImage {
            NSWorkspace.shared.icon(forFile: "/System/Applications/\(name).app")
        }
        typealias Window = SwitcherView.Item.Window
        let items = [
            SwitcherView.Item(name: "Notes", icon: icon("Notes"), windows: [.init(title: "Notes", isMinimized: false)]),
            SwitcherView.Item(name: "Safari", icon: icon("Safari"), windows: [
                Window(title: "Quarterly plan — Shared Docs", isMinimized: false),
                Window(title: "Release notes draft", isMinimized: false),
                Window(title: "Team calendar", isMinimized: false),
                Window(title: "Reading list", isMinimized: true),
            ]),
            SwitcherView.Item(name: "Calendar", icon: icon("Calendar"), windows: []),
            SwitcherView.Item(name: "Mail", icon: icon("Mail"), windows: [
                Window(title: "Inbox", isMinimized: false),
                Window(title: "Re: Launch checklist", isMinimized: false),
            ]),
            SwitcherView.Item(name: "System Settings", icon: icon("System Settings"), windows: [
                Window(title: "Accessibility", isMinimized: false),
            ]),
        ]
        var selection = SwitcherSelection(windowCounts: items.map(\.windows.count))
        selection.select(app: 1, window: 1)
        guard let png = SwitcherView.previewPNG(items, selection: selection) else { return }
        try? png.write(to: url)
    }
}
