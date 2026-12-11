import AppKit
import ApplicationServices

/// The Accessibility permission. Switch needs it both to watch the keyboard and to see and
/// move other apps' windows.
enum Accessibility {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows macOS's prompt, which it only ever does once for an app.
    static func requestTrust() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// How long to wait for an app to answer before giving up on it, so that one hung app
    /// can't stall the switcher. Applies to every element.
    static func limitWaiting() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25)
    }
}

extension AXUIElement {
    private func copy(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success ? value : nil
    }

    func string(_ attribute: String) -> String? { copy(attribute) as? String }

    func bool(_ attribute: String) -> Bool? { copy(attribute) as? Bool }

    func element(_ attribute: String) -> AXUIElement? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func elements(_ attribute: String) -> [AXUIElement] { copy(attribute) as? [AXUIElement] ?? [] }

    func canSet(_ attribute: String) -> Bool {
        var isSettable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(self, attribute as CFString, &isSettable) == .success && isSettable.boolValue
    }

    func set(_ attribute: String, _ value: CFTypeRef) {
        AXUIElementSetAttributeValue(self, attribute as CFString, value)
    }

    func perform(_ action: String) {
        AXUIElementPerformAction(self, action as CFString)
    }

    /// The window's frame in Accessibility's coordinates: from the top-left of the main
    /// display, y growing downward.
    var frame: CGRect? {
        guard let position = copy(kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = copy(kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    /// The window server's number for this window, which is what a picture of it is asked for
    /// by. Accessibility has no public way to tell: this is the private call that window
    /// managers use, looked up when the app runs, so that a macOS without it gives no number.
    var windowID: CGWindowID? {
        typealias GetWindow = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
        // RTLD_DEFAULT: search every library the app has loaded.
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow") else { return nil }
        var id: CGWindowID = 0
        return unsafeBitCast(symbol, to: GetWindow.self)(self, &id) == .success && id != 0 ? id : nil
    }

    /// Size, then position, then size again: shrinking first keeps a big window from being
    /// clamped to the screen it's leaving, and the second size catches a window that
    /// couldn't grow until it had moved.
    func setFrame(_ frame: CGRect) {
        var origin = frame.origin
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return }
        set(kAXSizeAttribute, extent)
        set(kAXPositionAttribute, position)
        set(kAXSizeAttribute, extent)
    }
}

/// One of an app's windows on the current Space.
struct AppWindow {
    let element: AXUIElement
    let title: String
    let isMinimized: Bool

    /// The window server's number for it, if that can be found.
    var id: CGWindowID? { element.windowID }

    /// The app's ordinary windows and dialogs, frontmost first. Palettes, popovers and the
    /// like are left out.
    static func all(of app: NSRunningApplication) -> [AppWindow] {
        AXUIElementCreateApplication(app.processIdentifier).elements(kAXWindowsAttribute).compactMap { window in
            let subrole = window.string(kAXSubroleAttribute)
            guard subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else { return nil }
            return AppWindow(
                element: window,
                title: window.string(kAXTitleAttribute) ?? "",
                isMinimized: window.bool(kAXMinimizedAttribute) ?? false)
        }
    }

    /// Presses the window's close button, as a click would. The app may ask about unsaved
    /// changes rather than close it.
    func close() {
        element.element(kAXCloseButtonAttribute)?.perform(kAXPressAction)
    }

    /// Brings `window` to the front, or without one just the app, as it last left itself.
    static func focus(_ window: AppWindow?, of app: NSRunningApplication) {
        if app.isHidden { app.unhide() }
        if let window {
            if window.isMinimized { window.element.set(kAXMinimizedAttribute, kCFBooleanFalse) }
            // Raised within its app first, so that when the app comes forward, this is the
            // window on top.
            window.element.set(kAXMainAttribute, kCFBooleanTrue)
            window.element.perform(kAXRaiseAction)
        }
        // Since macOS 14, `activate` is only a request, which may be turned down when it comes
        // from an app that isn't in front. Accessibility's "frontmost" is not.
        AXUIElementCreateApplication(app.processIdentifier).set(kAXFrontmostAttribute, kCFBooleanTrue)
        app.activate()
    }
}
