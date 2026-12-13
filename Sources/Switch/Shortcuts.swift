import AppKit
import Carbon.HIToolbox

/// Switch's keys, held as system-wide shortcuts. For as long as it runs, and only then,
/// macOS's own ⌘-Tab is off.
final class Shortcuts {
    enum Action: Equatable {
        case switcher(Switcher.Command)
        /// Taken from the app in front, and ignored.
        case nothing
    }

    struct Shortcut: Equatable {
        let key: Int
        /// Carbon's (`cmdKey` and the like).
        let modifiers: Int
        let action: Action
    }

    /// Whether the switcher is open. While it is, its other keys are held too, and letting go
    /// of ⌘ picks what's selected.
    var isSwitching = false {
        didSet {
            guard isSwitching != oldValue else { return }
            register()
            watchCommandKey()
        }
    }

    private(set) var isRunning = false
    private let perform: (Action) -> Void
    private var held: [(shortcut: Shortcut, hotKey: HotKey)] = []
    private var commandWatch: Timer?
    private var activity: NSObjectProtocol?

    init(perform: @escaping (Action) -> Void) {
        self.perform = perform
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        NativeCommandTab.setEnabled(false)
        register()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        isSwitching = false
        register()
        NativeCommandTab.setEnabled(true)
    }

    /// The shortcuts to hold. ⌘Tab always; and while the switcher is open, everything it
    /// answers to.
    static func shortcuts(whileSwitching: Bool) -> [Shortcut] {
        var all = [
            Shortcut(key: kVK_Tab, modifiers: cmdKey, action: .switcher(.nextApp)),
            Shortcut(key: kVK_Tab, modifiers: cmdKey | shiftKey, action: .switcher(.previousApp)),
        ]
        guard whileSwitching else { return all }
        let keys: [(key: Int, action: Action)] = [
            (kVK_LeftArrow, .switcher(.previousApp)), (kVK_RightArrow, .switcher(.nextApp)),
            (kVK_UpArrow, .switcher(.previousWindow)), (kVK_DownArrow, .switcher(.nextWindow)),
            (kVK_Return, .switcher(.commit)), (kVK_Escape, .switcher(.cancel)),
            (kVK_ANSI_Q, .switcher(.quit)),
            // In macOS's switcher this hides the selected app. Here it does nothing, but must
            // not reach the app in front, which would hide itself.
            (kVK_ANSI_H, .nothing),
        ]
        // Shift may still be down from ⌘⇧Tab, so each is held with and without it.
        for modifiers in [cmdKey, cmdKey | shiftKey] {
            all += keys.map { Shortcut(key: $0.key, modifiers: modifiers, action: $0.action) }
        }
        return all
    }

    /// Brings what's held into line with what should be, leaving alone the shortcuts that
    /// belong in both: one of them may be the very key being answered.
    private func register() {
        let wanted = isRunning ? Self.shortcuts(whileSwitching: isSwitching) : []
        held.removeAll { !wanted.contains($0.shortcut) }
        for shortcut in wanted where !held.contains(where: { $0.shortcut == shortcut }) {
            // One that something else already holds is left to it.
            if let hotKey = HotKey(key: shortcut.key, modifiers: shortcut.modifiers, action: { [weak self] in
                self?.perform(shortcut.action)
            }) {
                held.append((shortcut, hotKey))
            }
        }
    }

    /// Letting go of a key isn't something a shortcut reports, so while the switcher is open
    /// ⌘ is checked on every frame.
    private func watchCommandKey() {
        commandWatch?.invalidate()
        commandWatch = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        guard isSwitching else { return }
        // An app with no windows is soon napping, and macOS lets a napping app's timers run
        // seconds late. Not these: the switch has to follow the key.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Switching windows")
        commandWatch = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand) else { return }
                self.perform(.switcher(.commit))
            }
        }
    }
}
