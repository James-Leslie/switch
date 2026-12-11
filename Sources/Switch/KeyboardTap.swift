import AppKit
import Carbon.HIToolbox

/// Watches every key press system-wide for Switch's keys, and keeps them from reaching the
/// app in front. Needs the Accessibility permission.
///
/// The tap only decides which keys to take. What they do happens on the next turn of the run
/// loop, so that the tap always answers quickly: macOS switches off a tap that keeps the
/// keyboard waiting.
final class KeyboardTap {
    enum Action {
        case switcher(Switcher.Command)
        case snap(SnapSide)
    }

    /// True from ⌘Tab until ⌘ is let go, Esc or Return: while it is, Tab, the arrow keys,
    /// Esc and Return belong to the switcher, and other keys go nowhere.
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
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }

        let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
        // Arrow keys also carry the Fn and numeric keypad flags; only these four matter.
        let modifiers = event.flags.intersection([.maskCommand, .maskShift, .maskControl, .maskAlternate])

        switch type {
        case .flagsChanged:
            // Letting go of ⌘ picks what's selected. The event itself still goes through.
            if isSwitching, !modifiers.contains(.maskCommand) {
                isSwitching = false
                send(.switcher(.commit))
            }
            return false

        case .keyDown:
            if key == kVK_Tab, modifiers.contains(.maskCommand), modifiers.isDisjoint(with: [.maskControl, .maskAlternate]) {
                isSwitching = true
                send(.switcher(modifiers.contains(.maskShift) ? .previousApp : .nextApp))
                return true
            }
            if isSwitching {
                switch key {
                case kVK_LeftArrow: send(.switcher(.previousApp))
                case kVK_RightArrow: send(.switcher(.nextApp))
                case kVK_UpArrow: send(.switcher(.previousWindow))
                case kVK_DownArrow: send(.switcher(.nextWindow))
                case kVK_Escape:
                    isSwitching = false
                    send(.switcher(.cancel))
                case kVK_Return, kVK_ANSI_KeypadEnter:
                    isSwitching = false
                    send(.switcher(.commit))
                default: break
                }
                return true
            }
            if key == kVK_LeftArrow || key == kVK_RightArrow, modifiers == snapKeys.flags {
                send(.snap(key == kVK_LeftArrow ? .left : .right))
                return true
            }
            return false

        case .keyUp:
            return isSwitching && [kVK_Tab, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow].contains(key)

        default:
            return false
        }
    }

    private func send(_ action: Action) {
        // In order: each arrives after the ones before it.
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated { perform(action) }
        }
    }
}
