import AppKit
import SilkyCore
import SwiftUI

extension PowerMode {
    var symbol: String {
        switch self {
        case .battery: return "leaf.fill"
        case .balanced: return "gauge.with.dots.needle.50percent"
        case .performance: return "bolt.fill"
        }
    }
}

enum Pane: String, CaseIterable, Identifiable {
    case start = "Get Started", clean = "Clean Up", memory = "Memory", tuneUp = "Tune-Up", report = "Report", settings = "Settings"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .start: return "flag"
        case .clean: return "sparkles"
        case .memory: return "memorychip"
        case .tuneUp: return "checklist"
        case .report: return "doc.text"
        case .settings: return "gearshape"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var readings = Readings.current()
    @Published var profiles = PowerProfiles("")
    @Published var capabilities = Capabilities()
    @Published var message: String?
    @Published var isSwitching = false
    @Published var pane = Pane.clean

    @Published var cleanItems: [CleanItem] = []
    @Published var blockedFolders: [CleanItem] = []
    /// Off until asked for, because macOS then asks to allow each folder.
    @Published var findsOldFiles = UserDefaults.standard.bool(forKey: "silky.oldFiles")
    @Published var selection: Set<String> = []
    @Published var isScanning = false
    @Published var isCleaning = false
    @Published var hasScanned = false
    @Published var cleanSummary: CleanSummary?

    @Published var apps: [AppMemory] = []
    @Published var spotlight: [SpotlightFolder] = []
    @Published var projectFolders: [String] = []
    @Published var report = ""
    @Published var isReporting = false
    @Published var launchAtLogin = LaunchAtLogin.isEnabled

    @Published var keepAwake: Bool {
        didSet {
            UserDefaults.standard.set(keepAwake, forKey: "silky.keepAwake")
            updateKeepAwake()
        }
    }

    let cli: SilkyCLI
    private let awake = KeepAwake()
    private let monitor = PowerSourceMonitor()
    private var timer: Timer?

    init(live: Bool = true) {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("cli/silky").path ?? ""
        cli = SilkyCLI(path: ProcessInfo.processInfo.environment["SILKY_CLI"] ?? bundled)
        keepAwake = UserDefaults.standard.bool(forKey: "silky.keepAwake")
        guard live else { return }

        updateKeepAwake()
        monitor.onChange = { [weak self] in
            Task { @MainActor in self?.powerChanged() }
        }
        monitor.start()
        let center = NotificationCenter.default
        // Low Power Mode was switched somewhere else, such as System Settings.
        center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.loadProfiles() }
        }
        // The menu or a window opened. Readings only run while one is visible.
        center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.startWatching() }
        }
        Task {
            await loadCapabilities()
            await loadProfiles()
            await finishUpgrade()
        }
    }

    /// Opens the walkthrough once, on the first start.
    func shouldWelcome() -> Bool {
        let key = "silky.welcomed"
        guard !UserDefaults.standard.bool(forKey: key) else { return false }
        UserDefaults.standard.set(true, forKey: key)
        pane = .start
        return true
    }

    // MARK: Watching

    private var hasVisibleWindow: Bool {
        NSApp.windows.contains { $0.isVisible && $0.canBecomeKey }
    }

    private func startWatching() {
        refresh()
        Task { await loadProfiles() }
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard hasVisibleWindow else {
            timer?.invalidate()
            timer = nil
            return
        }
        refresh()
    }

    private func refresh() {
        readings = Readings.current()
        launchAtLogin = LaunchAtLogin.isEnabled
    }

    /// macOS also calls this for every battery percent, so it must stay cheap.
    private func powerChanged() {
        let before = readings.source
        readings = Readings.current()
        if readings.source != before {
            updateKeepAwake()
            Task { await loadProfiles() }
        }
    }

    private func loadProfiles() async {
        let result = await Command.run("/usr/bin/pmset", ["-g", "custom"])
        if result.succeeded { profiles = PowerProfiles(result.output) }
    }

    func loadCapabilities() async {
        let result = await cli.run(["capabilities"])
        if result.succeeded {
            capabilities = Capabilities(result.output)
        } else {
            message = "Part of Silky is missing. Please install it again."
        }
    }

    // MARK: Power modes

    /// Both power sources on a laptop, just the adapter on a desktop Mac.
    var sources: [PowerSource] { readings.hasBattery ? [.battery, .ac] : [.ac] }

    func mode(for source: PowerSource) -> PowerMode {
        profiles.mode(for: source, highPower: capabilities.highPower) ?? .balanced
    }

    var liveMode: PowerMode { mode(for: readings.source) }

    func title(of mode: PowerMode) -> String {
        switch mode {
        // "Battery" would make no sense on a Mac mini.
        case .battery: return readings.hasBattery ? "Battery" : "Low Power"
        case .balanced: return "Balanced"
        case .performance: return "Performance"
        }
    }

    func modes(for source: PowerSource) -> [PowerMode] {
        // Without High Power Mode, Performance on battery equals Balanced.
        source == .battery && !capabilities.highPower ? [.battery, .balanced] : PowerMode.allCases
    }

    var isRecommended: Bool {
        mode(for: .ac) == .performance && (!readings.hasBattery || mode(for: .battery) == .battery)
    }

    func apply(_ mode: PowerMode, on source: PowerSource) {
        guard mode != self.mode(for: source) else { return }
        change(["mode", mode.rawValue, "--source", source.rawValue])
    }

    func applyRecommended() { change(["mode", "auto"]) }

    func setGPULimit(percent: Int?) { change(["gpu", percent.map(String.init) ?? "default"]) }

    func resetPower() { change(["reset"]) }

    func setPermissions(_ enabled: Bool) { change(["permissions", enabled ? "install" : "remove"]) }

    private func change(_ arguments: [String]) {
        Task { await run(arguments) }
    }

    @discardableResult
    private func run(_ arguments: [String]) async -> Bool {
        guard !isSwitching else { return false }
        isSwitching = true
        message = nil
        let result = await cli.run(arguments)
        // Dismissing the password prompt is a choice, not an error.
        if !result.succeeded && result.status != Command.cancelled { message = result.message }
        await loadProfiles()
        await loadCapabilities()
        readings = Readings.current()
        isSwitching = false
        return result.succeeded
    }

    /// Version 1.0 kept Auto-Switch in the app. macOS now does the switching,
    /// so carry that choice over once.
    private func finishUpgrade() async {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "silky.autoSwitchEnabled") != nil else { return }
        let plugged = defaults.string(forKey: "silky.pluggedInMode") ?? "performance"
        if defaults.bool(forKey: "silky.autoSwitchEnabled"), capabilities.permissions != .off {
            guard await run(["mode", "auto", "--plugged", plugged]) else { return }
        }
        defaults.removeObject(forKey: "silky.autoSwitchEnabled")
        defaults.removeObject(forKey: "silky.pluggedInMode")
    }

    private func updateKeepAwake() {
        // Only while plugged in, so a forgotten switch can't drain the battery.
        awake.set(keepAwake && readings.source == .ac)
    }

    // MARK: Clean up

    var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.bytes }
    }

    var selectedItems: [CleanItem] { cleanItems.filter { selection.contains($0.path) } }

    func setFindsOldFiles(_ enabled: Bool) {
        findsOldFiles = enabled
        UserDefaults.standard.set(enabled, forKey: "silky.oldFiles")
    }

    func openTrash() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
    }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        let result = await cli.run(["clean", "--tsv"] + (findsOldFiles ? ["--old-files"] : []))
        let rows = CleanItem.parse(result.output)
        cleanItems = rows.filter { $0.group != .blocked }
        blockedFolders = rows.filter { $0.group == .blocked }
        selection = Set(cleanItems.filter(\.recommended).map(\.path))
        if !result.succeeded { message = result.message }
        hasScanned = true
        isScanning = false
    }

    func cleanSelected() async {
        guard !isCleaning, !selection.isEmpty else { return }
        isCleaning = true
        let result = await cli.run(["clean", "--paths-from-stdin"], input: selection.sorted().joined(separator: "\n") + "\n")
        cleanSummary = CleanSummary(result.output)
        isCleaning = false
        await scan()
        refresh()
    }

    // MARK: Memory

    func loadApps() async {
        apps = await Task.detached { AppMemory.current() }.value
    }

    func runningApp(_ app: AppMemory) -> NSRunningApplication? {
        guard let path = app.appPath, path != "/System/Library/CoreServices/Finder.app" else { return nil }
        return NSWorkspace.shared.runningApplications.first {
            $0.bundleURL?.path == path && $0.activationPolicy == .regular && $0 != .current
        }
    }

    /// The same as choosing Quit in the app: it can still ask to save work.
    func quit(_ app: AppMemory) {
        runningApp(app)?.terminate()
        Task {
            try? await Task.sleep(for: .seconds(2))
            await loadApps()
        }
    }

    // MARK: Tune-up

    func loadTuneUp() async {
        await loadCapabilities()
        spotlight = SpotlightFolder.parse(await cli.run(["spotlight", "--tsv"]).output)
    }

    /// Opens the settings page and shows the folder in Finder, ready to drag.
    func excludeFromSpotlight(_ folder: SpotlightFolder) {
        NSWorkspace.shared.selectFile(folder.path, inFileViewerRootedAtPath: "")
        open(.spotlight)
    }

    func shortenClaudeHistory() { change(["optimize", "--claude-cleanup"]) }

    func stopLeftovers() {
        change(["optimize", "--headless"] + (capabilities.simulators ? ["--simulators"] : []))
    }

    enum SettingsPage: String {
        case spotlight = "com.apple.Spotlight-Settings.extension?privacy"
        case display = "com.apple.Accessibility-Settings.extension?Display"
        case intelligence = "com.apple.Siri-Settings.extension"
        case loginItems = "com.apple.LoginItems-Settings.extension"
        case storage = "com.apple.settings.Storage"
        case files = "com.apple.settings.PrivacySecurity.extension?Privacy_FilesAndFolders"
    }

    func open(_ page: SettingsPage) {
        if let url = URL(string: "x-apple.systempreferences:" + page.rawValue) { NSWorkspace.shared.open(url) }
    }

    // MARK: Report

    func loadReport() async {
        guard !isReporting else { return }
        isReporting = true
        let result = await cli.run(["audit"])
        report = result.succeeded ? result.output : result.message
        isReporting = false
    }

    func copyReport() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }

    // MARK: Settings

    func setLaunchAtLogin(_ enabled: Bool) {
        do { try LaunchAtLogin.setEnabled(enabled) } catch { message = error.localizedDescription }
        launchAtLogin = LaunchAtLogin.isEnabled
        if enabled && !launchAtLogin { open(.loginItems) } // macOS wants approval there.
    }

    func loadFolders() async {
        projectFolders = await cli.run(["folders"]).output.split(separator: "\n").map(String.init)
    }

    func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Add"
        panel.message = "Choose a folder that holds your projects."
        guard panel.runModal() == .OK, let path = panel.url?.path else { return }
        Task {
            let result = await cli.run(["folders", "add", path])
            message = result.succeeded ? nil : result.message
            await loadFolders()
        }
    }

    func uninstall() {
        Task {
            // Do the steps that need approval first, so cancelling stops here.
            guard await run(["reset"]), await run(["permissions", "remove"]) else { return }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [cli.path, "uninstall", "--yes"]
            // It closes this app halfway through, so it can't write to a pipe.
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            do { try process.run() } catch { message = error.localizedDescription }
        }
    }
}
