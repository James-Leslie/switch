import Carbon.HIToolbox

/// One system-wide shortcut, held for as long as this object lives.
///
/// macOS is asked to watch for the shortcut and say when it's pressed, so Switch never sees
/// any other key. A shortcut held this way is kept from the app in front, needs no
/// permission, and still works while a password field has the keyboard, when macOS hides
/// key presses from everything else.
final class HotKey {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var lastID: UInt32 = 0
    private static var isListening = false

    private let id: UInt32
    private let registration: EventHotKeyRef

    /// `modifiers` are Carbon's (`cmdKey` and the like). Nil if the system won't register the
    /// shortcut, which is what happens when something else already holds it.
    init?(key: Int, modifiers: Int, action: @escaping () -> Void) {
        Self.listen()
        Self.lastID += 1
        id = Self.lastID
        var registration: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(key), UInt32(modifiers), EventHotKeyID(signature: OSType(0x5357_4348) /* 'SWCH' */, id: id),
            GetApplicationEventTarget(), 0, &registration)
        guard status == noErr, let registration else { return nil }
        self.registration = registration
        Self.actions[id] = action
    }

    isolated deinit {
        UnregisterEventHotKey(registration)
        Self.actions[id] = nil
    }

    /// Installs, once, the handler that every hotkey's presses arrive at.
    private static func listen() {
        guard !isListening else { return }
        isListening = true
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                var hotKey = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
                let id = hotKey.id
                // Carbon delivers hotkey events on the main thread.
                MainActor.assumeIsolated { HotKey.actions[id]?() }
                return noErr
            },
            1, &pressed, nil, nil)
    }
}
