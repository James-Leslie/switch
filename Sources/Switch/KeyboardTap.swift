import AppKit
import Carbon.HIToolbox

/// Watches every key press system-wide for Switch's keys, and keeps them from reaching the
/// app in front. Needs the Accessibility permission.
///
/// The tap only decides which keys to take. What they do happens on the next turn of the run
/// loop, so that the tap always answers quickly: macOS switches off a tap that keeps the
/// keyboard waiting.
final class KeyboardTap {
    enum Action: Equatable {
        case switcher(Switcher.Command)
        case snap(SnapSide)
    }

    /// True from ⌘Tab until ⌘ is let go, Esc or Return: while it is, Tab, the arrow keys,
    /// Esc and Return belong to the switcher, and other keys go nowhere. It never outlasts
    /// ⌘ being held.
    var isSwitching = false
    var snapKeys = SnapKeys.current

    private let perform: (Action) -> Void
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    init(perform: @escaping (Action) -> Void) {
        self.perform = perform
    }

    var isRunning: Bool { tap != nil }

    /// Returns false if macOS won't allow the tap, which is the case until Switch has the
    /// Accessibility permission.
    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                // The tap's run loop source is on the main run loop.
                let swallow = MainActor.assumeIsolated {
                    Unmanaged<KeyboardTap>.fromOpaque(userInfo).takeUnretainedValue().handle(type, event)
                }
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        isSwitching = false
    }

    /// Returns true to keep the event from the app in front.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // macOS turned the tap off, and keys went by unseen meanwhile. If ⌘ was let go
            // among them, the switch it was waiting for happens now.
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            if isSwitching, !CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand) {
                isSwitching = false
                send(.switcher(.commit))
            }
            return false
        }

        let kind: KeyPress.Kind
        switch type {
        case .keyDown: kind = .down
        case .keyUp: kind = .up
        case .flagsChanged: kind = .modifiers
        default: return false
        }
        let press = KeyPress(
            kind: kind,
            key: Int(event.getIntegerValueField(.keyboardEventKeycode)),
            modifiers: event.flags,
            isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        let verdict = Self.verdict(on: press, isSwitching: isSwitching, snapKeys: snapKeys)
        isSwitching = verdict.isSwitching
        if let action = verdict.action { send(action) }
        return verdict.swallow
    }

    /// One key event, as far as Switch cares about it.
    struct KeyPress {
        enum Kind {
            case down, up
            /// A modifier key (⌘, ⇧, ⌃, ⌥) went down or up.
            case modifiers
        }

        let kind: Kind
        let key: Int
        let modifiers: CGEventFlags
        var isRepeat = false
    }

    /// What to do about a key event.
    struct Verdict: Equatable {
        /// Keep it from the app in front.
        var swallow = false
        var action: Action?
        /// Whether the switcher has the keyboard from here on.
        var isSwitching: Bool
    }

    /// Decides what a key event means. Kept apart from the tap itself so that it can be
    /// tested: a mistake here can leave the whole keyboard dead.
    static func verdict(on press: KeyPress, isSwitching: Bool, snapKeys: SnapKeys) -> Verdict {
        var verdict = Verdict(isSwitching: isSwitching)
        // Arrow keys also carry the Fn and numeric keypad flags; only these four matter.
        let modifiers = press.modifiers.intersection([.maskCommand, .maskShift, .maskControl, .maskAlternate])
        let hasCommand = modifiers.contains(.maskCommand)

        switch press.kind {
        case .modifiers:
            // Letting go of ⌘ picks what's selected. The event itself still goes through.
            if isSwitching, !hasCommand {
                verdict.isSwitching = false
                verdict.action = .switcher(.commit)
            }

        case .down:
            if press.key == kVK_Tab, hasCommand, modifiers.isDisjoint(with: [.maskControl, .maskAlternate]) {
                verdict.isSwitching = true
                verdict.action = .switcher(modifiers.contains(.maskShift) ? .previousApp : .nextApp)
                verdict.swallow = true
            } else if isSwitching, !hasCommand {
                // ⌘ was let go without the tap seeing it. Never keep the keyboard on the
                // strength of a ⌘ that isn't held: finish the switch and let the key through.
                verdict.isSwitching = false
                verdict.action = .switcher(.commit)
            } else if isSwitching {
                verdict.swallow = true
                switch press.key {
                case kVK_LeftArrow: verdict.action = .switcher(.previousApp)
                case kVK_RightArrow: verdict.action = .switcher(.nextApp)
                case kVK_UpArrow: verdict.action = .switcher(.previousWindow)
                case kVK_DownArrow: verdict.action = .switcher(.nextWindow)
                case kVK_Escape:
                    verdict.isSwitching = false
                    verdict.action = .switcher(.cancel)
                case kVK_Return, kVK_ANSI_KeypadEnter:
                    verdict.isSwitching = false
                    verdict.action = .switcher(.commit)
                default: break
                }
            } else if press.key == kVK_LeftArrow || press.key == kVK_RightArrow, modifiers == snapKeys.flags {
                verdict.swallow = true
                // A held key repeats, and a second snap the same way would send the window on
                // to the next display. One press, one snap.
                if !press.isRepeat {
                    verdict.action = .snap(press.key == kVK_LeftArrow ? .left : .right)
                }
            }

        case .up:
            verdict.swallow = isSwitching
                && [kVK_Tab, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow].contains(press.key)
        }
        return verdict
    }

    private func send(_ action: Action) {
        // In order: each arrives after the ones before it.
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated { perform(action) }
        }
    }
}
