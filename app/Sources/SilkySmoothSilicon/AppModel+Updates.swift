import AppKit
import SilkyCore

/// Update checks and storage alerts. Both run once an hour from one timer.
extension AppModel {
    var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    func startHourlyChecks() {
        alerts.onOpen = { [weak self] pane in self?.show(pane) }
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.hourlyCheck() }
        }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        Task { await hourlyCheck() }
    }

    private func hourlyCheck() async {
        let defaults = UserDefaults.standard
        let now = Date()
        if checksForUpdates, now.timeIntervalSince(defaults.object(forKey: "silky.updateChecked") as? Date ?? .distantPast) > 86_400 {
            defaults.set(now, forKey: "silky.updateChecked")
            await checkForUpdate(manual: false)
        }
        let free = Readings.current().diskFree
        if alertsOn, StorageAlert.isDue(free: free, last: defaults.object(forKey: "silky.storageAlerted") as? Date, now: now) {
            defaults.set(now, forKey: "silky.storageAlerted")
            alerts.send("Storage is running low", "\(free.fileSize) free. Click to see what you can clean up.", opens: .clean)
        }
    }

    // MARK: Alerts

    func setAlerts(_ enabled: Bool) {
        Task {
            let allowed = enabled ? await alerts.requestPermission() : false
            alertsOn = allowed
            UserDefaults.standard.set(allowed, forKey: "silky.alerts")
            if enabled && !allowed {
                message = "macOS is blocking notifications. Allow them for Silky Smooth Silicon, then turn this on again."
                open(.notifications)
            }
        }
    }

    // MARK: Updates

    func checkForUpdate(manual: Bool) async {
        let result = await cli.run(["update", "--check"])
        let words = result.output.split(whereSeparator: \.isWhitespace).map(String.init)
        if result.succeeded, words.count == 2, words[0] == "available" {
            updateVersion = words[1]
            updateStatus = "Version \(words[1]) is available."
            if !manual && alertsOn { alerts.send("Silky \(words[1]) is available", "Click to update.", opens: .settings) }
        } else if result.succeeded {
            updateVersion = nil
            updateStatus = "You have the latest version."
        } else if manual {
            updateStatus = result.message
        }
    }

    /// The installer replaces this app, closes it and opens the new version.
    func installUpdate() {
        guard !isUpdating else { return }
        isUpdating = true
        message = nil
        // It outlives this app, so its output goes to a file, not a pipe.
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("silky-update.log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [cli.path, "update"]
        process.standardInput = FileHandle.nullDevice
        let output = FileHandle(forWritingAtPath: log.path) ?? .nullDevice
        process.standardOutput = output
        process.standardError = output
        process.terminationHandler = { [weak self] process in
            let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            let result = CommandResult(status: process.terminationStatus, output: "", errorOutput: text)
            Task { @MainActor in
                self?.isUpdating = false
                if !result.succeeded { self?.message = result.message }
            }
        }
        do { try process.run() } catch {
            isUpdating = false
            message = error.localizedDescription
        }
    }
}
