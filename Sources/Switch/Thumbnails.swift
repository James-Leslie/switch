import AppKit
// Its windows are fixed descriptions, safe to hand between tasks, though it doesn't say so.
@preconcurrency import ScreenCaptureKit

/// The Screen Recording permission, which macOS wants before it hands over a picture of
/// another app's window. Switch works without it: the preview then shows no picture.
enum ScreenRecording {
    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows macOS's prompt, which it only ever does once for an app.
    static func request() {
        CGRequestScreenCaptureAccess()
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Small pictures of windows, for the switcher's preview and the snap assist. They are taken
/// as they're asked for, and kept only for as long as this is.
final class Thumbnails {
    /// The pictures taken so far.
    private(set) var images: [CGWindowID: CGImage] = [:]

    /// The largest a picture is shown, in points.
    private let size: CGSize
    private let onChange: () -> Void
    private var requested: Set<CGWindowID> = []
    /// Every window that can be pictured, which takes a moment to find out: asked for once,
    /// straight away.
    private let windows: Task<[CGWindowID: SCWindow], Never>

    /// `onChange` is called as each picture arrives. The first time pictures are wanted is
    /// when macOS asks whether Switch may take them.
    init(fitting size: CGSize, onChange: @escaping () -> Void) {
        self.size = size
        self.onChange = onChange
        if !ScreenRecording.isAllowed { ScreenRecording.request() }
        windows = Task {
            guard ScreenRecording.isAllowed,
                  let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
            else { return [:] }
            return Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// Takes the pictures of these windows that haven't been asked for already.
    func load(_ ids: [CGWindowID]) {
        for id in ids where requested.insert(id).inserted {
            Task {
                guard let window = await windows.value[id], let image = await picture(of: window) else { return }
                images[id] = image
                onChange()
            }
        }
    }

    private func picture(of window: SCWindow) async -> CGImage? {
        let frame = window.frame
        guard frame.width > 0, frame.height > 0 else { return nil }
        // No bigger than it will be shown, on the sharpest screen there is.
        let sharpest = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let scale = min(size.width / frame.width, size.height / frame.height, 1) * sharpest
        let configuration = SCStreamConfiguration()
        configuration.width = Int((frame.width * scale).rounded())
        configuration.height = Int((frame.height * scale).rounded())
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration)
    }
}
