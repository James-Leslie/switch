import AppKit

extension NSRunningApplication {
    /// Its icon, or the plain one every app starts with.
    var displayIcon: NSImage { icon ?? NSWorkspace.shared.icon(for: .application) }
}

/// The apps ⌘-Tab offers, most recently used first, the way macOS's own switcher orders them.
final class RecentApps: NSObject {
    /// Called when an app quits.
    var onQuit: (NSRunningApplication) -> Void = { _ in }

    /// While true, an app coming forward doesn't count as used. The switcher brings windows
    /// forward to show them, and only the one settled on has been used.
    var isPaused = false

    /// Process IDs, most recently active first. Apps never seen active go after these.
    private var order: [pid_t] = []

    override init() {
        super.init()
        // Until apps start being activated, the stacking order of windows on screen is the
        // best guess at which were used last.
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        for window in windows where window[kCGWindowLayer as String] as? Int == 0 {
            if let pid = window[kCGWindowOwnerPID as String] as? pid_t, !order.contains(pid) {
                order.append(pid)
            }
        }
        if let front = NSWorkspace.shared.frontmostApplication { bringToFront(front.processIdentifier) }

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(didActivate(_:)),
                           name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(didTerminate(_:)),
                           name: NSWorkspace.didTerminateApplicationNotification, object: nil)
    }

    /// Ordinary apps (the ones with a Dock icon), most recent first.
    var apps: [NSRunningApplication] {
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0 != .current && !$0.isTerminated
        }
        return Self.sorted(running.map(\.processIdentifier), by: order).compactMap { pid in
            running.first { $0.processIdentifier == pid }
        }
    }

    /// `pids` in the order of `recent`; any it doesn't mention keep their order, after it.
    static func sorted(_ pids: [pid_t], by recent: [pid_t]) -> [pid_t] {
        pids.enumerated()
            .sorted { a, b in
                let rankA = recent.firstIndex(of: a.element) ?? .max
                let rankB = recent.firstIndex(of: b.element) ?? .max
                return rankA == rankB ? a.offset < b.offset : rankA < rankB
            }
            .map(\.element)
    }

    /// Counts `app` as the one used last.
    func use(_ app: NSRunningApplication) {
        bringToFront(app.processIdentifier)
    }

    private func bringToFront(_ pid: pid_t) {
        order.removeAll { $0 == pid }
        order.insert(pid, at: 0)
    }

    @objc private func didActivate(_ notification: Notification) {
        guard !isPaused,
              let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        else { return }
        bringToFront(app.processIdentifier)
    }

    @objc private func didTerminate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        order.removeAll { $0 == app.processIdentifier }
        onQuit(app)
    }
}
