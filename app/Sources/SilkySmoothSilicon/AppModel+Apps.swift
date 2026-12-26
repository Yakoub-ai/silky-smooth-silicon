import AppKit
import SilkyCore

/// Running apps and memory, and uninstalling apps.
extension AppModel {
    // MARK: Running apps

    func loadApps() async {
        let before = cpuTimes
        let now = await Task.detached { AppMemory.current() }.value
        cpuTimes = Dictionary(uniqueKeysWithValues: now.map { ($0.id, $0.cpuSeconds) })
        cpuInterval = ProcessInfo.processInfo.systemUptime - cpuSampled
        cpuSampled += cpuInterval
        apps = Array(now.prefix(20))
        idleApps = now.filter { app in
            // A long export or music in the background is not idle.
            guard let earlier = before[app.id], let hours = idleHours(app), runningApp(app)?.activationPolicy == .regular else { return false }
            return hours >= AppActivity.idleHours && (app.cpuSeconds - earlier) / max(cpuInterval, 1) < 0.01
        }
    }

    func runningApp(_ app: AppMemory) -> NSRunningApplication? {
        guard let path = app.appPath, !path.hasPrefix("/System/") || path.hasPrefix("/System/Applications/") else { return nil }
        return NSWorkspace.shared.runningApplications.first {
            $0.bundleURL?.path == path && $0.activationPolicy != .prohibited && $0 != .current
        }
    }

    func idleHours(_ app: AppMemory) -> Int? {
        runningApp(app).map { Int(activity.idleSeconds($0) / 3600) }
    }

    /// The same as choosing Quit in the app: it can still ask to save work.
    func quit(_ app: AppMemory) {
        runningApp(app)?.terminate()
        reloadAppsSoon()
    }

    func quitIdleApps() {
        idleApps.forEach { runningApp($0)?.terminate() }
        reloadAppsSoon()
    }

    /// Asks a background program to finish. macOS refuses for other users' programs.
    func stop(_ app: AppMemory) {
        guard app.canStop else { return }
        app.stop()
        reloadAppsSoon()
    }

    private func reloadAppsSoon() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            await loadApps()
        }
    }

    // MARK: Installed apps

    func loadInstalledApps() async {
        installedApps = CleanItem.parse(await cli.run(["apps", "--tsv"]).output)
    }

    func planRemoval(of app: CleanItem) async -> CleanSummary {
        CleanSummary(await cli.run(["apps", "remove", app.path, "--dry-run"]).output)
    }

    func remove(_ app: CleanItem) async {
        guard !isCleaning else { return }
        isCleaning = true
        let result = await cli.run(["apps", "remove", app.path, "--yes"])
        let summary = CleanSummary(result.output)
        isCleaning = false
        appSummary = summary.trashed > 0 ? "Moved \(app.title) to the Trash (\(summary.trashedBytes.fileSize))." : nil
        message = summary.problems.first ?? (result.succeeded ? nil : result.message)
        await loadInstalledApps()
    }
}
