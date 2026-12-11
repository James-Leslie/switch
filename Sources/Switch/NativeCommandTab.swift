import Foundation

/// macOS's own ⌘-Tab. The Dock takes ⌘Tab before any app sees it, so Switch turns the
/// Dock's switcher off while its own is running and back on when it stops.
///
/// There is no public way to do this. It uses the private CoreGraphics call that AltTab and
/// similar apps use, looked up when the app runs, so that a macOS without it simply leaves
/// the native switcher in place.
enum NativeCommandTab {
    private typealias SetEnabled = @convention(c) (UInt32, Bool) -> Int32

    private static let setter: SetEnabled? = {
        // RTLD_DEFAULT: search every library the app has loaded.
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSSetSymbolicHotKeyEnabled") else {
            return nil
        }
        return unsafeBitCast(symbol, to: SetEnabled.self)
    }()

    /// ⌘Tab and ⌘⇧Tab, in the system's numbering of its own shortcuts.
    private static let shortcuts: [UInt32] = [1, 2]

    /// The setting lasts for the login session, not for the life of Switch: it has to be
    /// turned back on before Switch exits.
    static func setEnabled(_ isEnabled: Bool) {
        guard let setter else {
            NSLog("Switch: can't turn macOS's own ⌘-Tab \(isEnabled ? "on" : "off") on this version of macOS")
            return
        }
        for shortcut in shortcuts { _ = setter(shortcut, isEnabled) }
    }
}
