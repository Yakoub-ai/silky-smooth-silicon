import AppKit

/// Remembers when each app was last in front. Only listens for app switches, so
/// it costs nothing in between. Counts time awake: a night asleep is not idle.
@MainActor
final class AppActivity {
    static let idleHours = 4
    private let started = ProcessInfo.processInfo.systemUptime
    private var lastUsed: [pid_t: TimeInterval] = [:]

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didDeactivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                let pid = app.processIdentifier
                let ended = name == NSWorkspace.didTerminateApplicationNotification
                MainActor.assumeIsolated { self?.lastUsed[pid] = ended ? nil : ProcessInfo.processInfo.systemUptime }
            }
        }
    }

    /// Apps not seen in front yet count from when Silky started.
    func idleSeconds(_ app: NSRunningApplication) -> TimeInterval {
        app.isActive ? 0 : ProcessInfo.processInfo.systemUptime - (lastUsed[app.processIdentifier] ?? started)
    }
}
