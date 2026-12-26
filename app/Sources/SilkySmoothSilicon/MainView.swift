import SilkyCore
import SwiftUI

struct MainView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: Binding(get: { model.pane }, set: { if let pane = $0 { model.pane = pane } })) {
                Label($0.rawValue, systemImage: $0.symbol).tag($0)
            }
            .navigationSplitViewColumnWidth(170)
        } detail: {
            PaneContent(model: model)
                .navigationTitle(model.pane.rawValue)
        }
        .frame(minWidth: 680, minHeight: 460)
    }
}

struct PaneContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            switch model.pane {
            case .start: StartView(model: model)
            case .clean: CleanView(model: model)
            case .memory: MemoryView(model: model)
            case .tuneUp: TuneUpView(model: model)
            case .report: ReportView(model: model)
            case .settings: SettingsView(model: model)
            }
            if let message = model.message {
                Divider()
                HStack {
                    Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Spacer()
                    Button("Dismiss") { model.message = nil }
                }
                .padding(12)
            }
        }
    }
}

struct CleanView: View {
    @ObservedObject var model: AppModel
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            if !model.hasScanned {
                ContentUnavailableView { ProgressView() } description: { Text("Looking for old builds and caches…") }
            } else {
                List {
                    ForEach(model.blockedFolders) { blocked($0) }
                    if model.cleanItems.isEmpty { Text("Nothing here worth removing.").foregroundStyle(.secondary) }
                    if !model.findsOldFiles { oldFilesOffer }
                    section(.files, "Old files", "In Downloads and Desktop, not used for 90 days (installers: 14). Tick what you don't need. It goes to the Trash.")
                    section(.projects, "Old builds", "Build output your projects can recreate. Projects used in the last 14 days start unticked.")
                    section(.caches, "Caches", "Apps and tools refill these when they need them.")
                }
            }
            Divider()
            footer
        }
        .task { await model.scan() }
        .confirmationDialog("Clean \(count(model.selection.count)) (\(model.selectedBytes.fileSize))?", isPresented: $confirming) {
            Button("Clean", role: .destructive) { Task { await model.cleanSelected() } }
        } message: {
            Text(confirmation)
        }
    }

    private func count(_ n: Int) -> String { n == 1 ? "1 item" : "\(n) items" }

    private var confirmation: String {
        let files = model.selectedItems.filter { $0.group == .files }.count
        var parts: [String] = []
        if files < model.selection.count {
            parts.append("Caches and builds are deleted permanently. Your next build or download may take longer.")
        }
        if files > 0 { parts.append("\(files == 1 ? "1 old file goes" : "\(files) old files go") to the Trash.") }
        return parts.joined(separator: " ")
    }

    private var oldFilesOffer: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Look for old files too?")
                Text("Finds forgotten downloads and installers. macOS will ask you to allow Downloads and Desktop.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Look for Old Files") { model.setFindsOldFiles(true); Task { await model.scan() } }
                .disabled(model.isScanning || model.isCleaning)
        }
        .padding(.vertical, 4)
    }

    private func blocked(_ folder: CleanItem) -> some View {
        HStack {
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text("macOS is blocking \(folder.title)")
                    Text("Turn it on under Silky Smooth Silicon, then click Scan Again.").font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "lock.fill").foregroundStyle(.orange)
            }
            Spacer()
            Button("Open Settings…") { model.open(.files) }
        }
        .padding(.vertical, 4)
        .help(folder.path)
    }

    @ViewBuilder
    private func section(_ group: CleanItem.Group, _ title: String, _ note: String) -> some View {
        let items = model.cleanItems.filter { $0.group == group }
        if !items.isEmpty {
            Section {
                ForEach(items) { row($0) }
            } header: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(note).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func row(_ item: CleanItem) -> some View {
        Toggle(isOn: Binding(
            get: { model.selection.contains(item.path) },
            set: { if $0 { model.selection.insert(item.path) } else { model.selection.remove(item.path) } }
        )) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                    Text(item.blocker.map { "Quit \($0) first." } ?? item.note).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(item.bytes.fileSize).monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .disabled(item.blocker != nil || model.isCleaning)
        .help(item.path)
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.selectFile(item.path, inFileViewerRootedAtPath: "") }
        }
    }

    private var footer: some View {
        HStack {
            if model.isCleaning {
                ProgressView().controlSize(.small)
                Text("Cleaning…")
            } else if let summary = model.cleanSummary {
                VStack(alignment: .leading, spacing: 1) {
                    if summary.freedBytes > 0 || summary.trashed == 0 { Text("Freed about \(summary.freedBytes.fileSize).") }
                    if summary.trashed > 0 { Text("Moved \(summary.trashedBytes.fileSize) to the Trash. Empty it to free the space.") }
                    if let first = summary.problems.first {
                        Text(summary.problems.count == 1 ? first : "\(first), and \(summary.problems.count - 1) more")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
            } else if model.hasScanned {
                Text("\(model.readings.diskFree.fileSize) free").foregroundStyle(.secondary)
            }
            if !model.isCleaning, let summary = model.cleanSummary, summary.trashed > 0 {
                Button("Open Trash") { model.openTrash() }
            }
            Spacer()
            if model.isScanning && model.hasScanned { ProgressView().controlSize(.small) }
            Button("Scan Again") { model.cleanSummary = nil; Task { await model.scan() } }
                .disabled(model.isScanning || model.isCleaning)
            Button("Clean \(model.selectedBytes.fileSize)…") { confirming = true }
                .buttonStyle(.borderedProminent)
                .disabled(model.selection.isEmpty || model.isCleaning || model.isScanning)
        }
        .padding(12)
    }
}

struct MemoryView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let r = model.readings
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline).font(.title3.bold())
                Text("\(r.memoryUsed.memorySize) of \(r.memoryTotal.memorySize) in use, \(r.swapUsed.memorySize) moved to storage. A full bar is normal: macOS uses spare memory to make things faster.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            Divider()
            List(model.apps) { app in
                let running = model.runningApp(app)
                HStack(spacing: 10) {
                    Image(nsImage: app.appPath.map { NSWorkspace.shared.icon(forFile: $0) } ?? NSWorkspace.shared.icon(for: .unixExecutable))
                        .resizable().frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(app.name)
                        if app.processes > 1 {
                            Text("\(app.processes) processes").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(app.bytes.memorySize).monospacedDigit().foregroundStyle(.secondary)
                    Button("Quit") { model.quit(app) }
                        .opacity(running == nil ? 0 : 1)
                        .disabled(running == nil)
                        .accessibilityHidden(running == nil)
                        .accessibilityLabel("Quit \(app.name)")
                }
                .padding(.vertical, 2)
            }
        }
        .task {
            while !Task.isCancelled {
                await model.loadApps()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private var headline: String {
        switch model.readings.memoryPressure {
        case .normal: return "Memory is fine"
        case .elevated: return "Memory is getting full. Quit an app you're not using."
        case .critical: return "Memory is very full. Quit a large app below to speed things up."
        }
    }
}

struct TuneUpView: View {
    @ObservedObject var model: AppModel
    @State private var confirmingHistory = false
    private let workspace = NSWorkspace.shared

    var body: some View {
        Form {
            Section("Battery and background work") {
                ForEach(model.spotlight.filter(\.isIndexed)) { folder in
                    row(false, "Spotlight indexes \((folder.path as NSString).abbreviatingWithTildeInPath)",
                        "Each build makes Spotlight work again. Click Search Privacy at the bottom of the settings page, then drag the folder in from Finder.") {
                        Button("Exclude…") { model.excludeFromSpotlight(folder) }
                    }
                }
                if !model.spotlight.isEmpty && !model.spotlight.contains(where: \.isIndexed) {
                    row(true, "Spotlight skips your project folders", "Builds won't trigger indexing.") {}
                }
                if model.capabilities.iCloudDocuments {
                    row(false, "iCloud syncs Desktop and Documents", "Projects stored there upload on every build. Keep them in another folder, such as ~/Code.") {}
                }
                row(nil, "Login items", "Fewer apps at login means a faster start and less running in the background.") {
                    Button("Review…") { model.open(.loginItems) }
                }
                row(nil, "Leftover developer tools", "Stops abandoned test browsers\(model.capabilities.simulators ? " and running iOS Simulators" : "").") {
                    Button("Stop") { model.stopLeftovers() }.disabled(model.isSwitching)
                }
                if workspace.urlForApplication(withBundleIdentifier: "com.google.Chrome") != nil {
                    row(nil, "Chrome Memory Saver", "In Chrome, open Settings, then Performance, and turn on Memory Saver.") {}
                }
                if workspace.urlForApplication(withBundleIdentifier: "com.docker.docker") != nil {
                    row(nil, "Docker Desktop", "Keeps memory reserved while open. Quit it when you're not using containers.") {}
                }
            }
            Section("Graphics") {
                row(workspace.accessibilityDisplayShouldReduceTransparency ? true : nil, "Reduce transparency", "Solid backgrounds are less work for the graphics chip.") {
                    Button("Open…") { model.open(.display) }
                }
                row(workspace.accessibilityDisplayShouldReduceMotion ? true : nil, "Reduce motion", "Fewer animations. Mostly a matter of taste.") {
                    Button("Open…") { model.open(.display) }
                }
            }
            Section("Storage") {
                row(model.readings.diskFree >= 60_000_000_000, "\(model.readings.diskFree.fileSize) free",
                    "Keep 60 GB or more free, so macOS has room when memory fills up.") {
                    Button("Clean Up") { model.pane = .clean }
                }
                row(nil, "Apple Intelligence", "Its models take several gigabytes. Turn it off if you don't use it.") {
                    Button("Open…") { model.open(.intelligence) }
                }
                row(nil, "System storage", "Large files, unused apps and iOS backups.") {
                    Button("Open…") { model.open(.storage) }
                }
                if let days = model.capabilities.claudeHistoryDays {
                    row(days <= 7, "Claude Code keeps \(days) days of chat history", "Seven days saves space. Older chats are deleted for good.") {
                        if days > 7 { Button("Keep 7 Days…") { confirmingHistory = true } }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task { await model.loadTuneUp() }
        // Status can change in System Settings, so look again on return.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.loadTuneUp() }
        }
        .confirmationDialog("Delete Claude Code chats older than 7 days?", isPresented: $confirmingHistory) {
            Button("Keep 7 Days", role: .destructive) { model.shortenClaudeHistory() }
        } message: {
            Text("Claude Code will permanently delete older chat history the next time it starts, and keep doing so.")
        }
    }

}

/// status: true is done, false needs attention, nil is only a suggestion.
@MainActor
private func row(_ status: Bool?, _ title: String, _ detail: String, @ViewBuilder action: () -> some View) -> some View {
    LabeledContent {
        action()
    } label: {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: status == true ? "checkmark.circle.fill" : status == false ? "exclamationmark.circle.fill" : "circle.dotted")
                .foregroundStyle(status == true ? Color.green : status == false ? Color.orange : Color.secondary)
                .accessibilityLabel(status == true ? "Done" : status == false ? "Needs attention" : "Suggestion")
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The walkthrough: each step says what it does and what macOS will ask.
struct StartView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                Text("Set up what you want, in any order. Every step is optional, and Settings can restore your power settings or remove Silky.")
                    .foregroundStyle(.secondary)
            }
            Section("Set up") {
                row(done(model.isRecommended), "Use the recommended power modes",
                    model.readings.hasBattery
                        ? "Saves energy on battery, full speed when plugged in.\(passwordNote)"
                        : "Full speed, and the Mac doesn't sleep by itself.\(passwordNote)") {
                    if !model.isRecommended { Button("Use") { model.applyRecommended() }.disabled(model.isSwitching) }
                }
                row(model.capabilities.permissions == .outdated ? false : done(model.capabilities.permissions == .on),
                    "Switch modes without a password", "Asks for your password one last time. Covers only power modes and the GPU memory limit.") {
                    if model.capabilities.permissions != .on {
                        Button(model.capabilities.permissions == .outdated ? "Update" : "Allow") { model.setPermissions(true) }
                            .disabled(model.isSwitching)
                    }
                }
                row(done(model.launchAtLogin), "Open Silky when you log in", "macOS may ask you to approve it under Login Items.") {
                    if !model.launchAtLogin { Button("Turn On") { model.setLaunchAtLogin(true) } }
                }
                row(nil, "Free up space",
                    "Lists old builds and caches. macOS may ask to allow Documents, because projects are often there. Nothing is deleted until you confirm.") {
                    Button("Clean Up") { model.pane = .clean }
                }
                row(nil, "Reduce background work", "Checks Spotlight, login items and visual effects.") {
                    Button("Tune-Up") { model.pane = .tuneUp }
                }
            }
            Section("Where to find Silky") {
                Label("Click this icon in the menu bar, at the top right of your screen. If it's missing, the menu bar may be full: quit another menu bar app.",
                      systemImage: model.liveMode.symbol)
            }
        }
        .formStyle(.grouped)
        .task { await model.loadCapabilities() }
    }

    private func done(_ value: Bool) -> Bool? { value ? true : nil }

    private var passwordNote: String { model.capabilities.permissions == .off ? " Asks for your password." : "" }
}

struct ReportView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Text(model.report.isEmpty ? "Checking this Mac…" : model.report)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            Divider()
            HStack {
                Text("Checking changes nothing.").foregroundStyle(.secondary)
                Spacer()
                if model.isReporting { ProgressView().controlSize(.small) }
                Button("Check Again") { Task { await model.loadReport() } }.disabled(model.isReporting)
                Button("Copy") { model.copyReport() }.disabled(model.report.isEmpty)
            }
            .padding(12)
        }
        .task { if model.report.isEmpty { await model.loadReport() } }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var confirmingUninstall = false

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                Toggle(isOn: Binding(get: { model.capabilities.permissions == .on }, set: { model.setPermissions($0) })) {
                    Text("Switch modes without a password")
                    Text("Lets your account change six power settings and the GPU memory limit. Nothing else.")
                }
                .disabled(model.isSwitching)
            }
            if model.capabilities.gpuLimitAdjustable {
                Section {
                    Picker(selection: gpuPercent) {
                        Text("macOS default").tag(0)
                        ForEach(gpuChoices, id: \.self) { Text("\($0)% of memory").tag($0) }
                    } label: {
                        Text("GPU memory limit")
                        Text("Raise it to run larger AI models on this Mac. Goes back to default when you restart.")
                    }
                    .disabled(model.isSwitching)
                }
            }
            Section("Access to your files") {
                LabeledContent {
                    Button("Open…") { model.open(.files) }
                } label: {
                    Text("Folders macOS lets Silky read")
                    Text("Documents for old builds; Downloads and Desktop for old files. macOS asks the first time each is needed.")
                }
                Toggle("Look for old files in Downloads and Desktop", isOn: Binding(get: { model.findsOldFiles }, set: { model.setFindsOldFiles($0) }))
            }
            Section("Project folders searched for old builds") {
                ForEach(model.projectFolders, id: \.self) { Text(($0 as NSString).abbreviatingWithTildeInPath) }
                if model.projectFolders.isEmpty { Text("None found").foregroundStyle(.secondary) }
                Button("Add Folder…") { model.addFolder() }
            }
            Section("Undo") {
                LabeledContent {
                    Button("Restore") { model.resetPower() }.disabled(model.isSwitching)
                } label: {
                    Text("Power settings")
                    Text("Back to how they were before Silky, or Apple's defaults.")
                }
                LabeledContent {
                    Button("Uninstall…", role: .destructive) { confirmingUninstall = true }.disabled(model.isSwitching)
                } label: {
                    Text("Silky Smooth Silicon")
                    Text("Removes the app and everything it added.")
                }
            }
        }
        .formStyle(.grouped)
        .task { await model.loadFolders() }
        .confirmationDialog("Uninstall Silky Smooth Silicon?", isPresented: $confirmingUninstall) {
            Button("Uninstall", role: .destructive) { model.uninstall() }
        } message: {
            Text("Your power settings are restored, and the app, the silky command and its settings are removed.")
        }
    }

    private var currentPercent: Int {
        let total = model.readings.memoryTotal / 1_048_576
        return total > 0 ? Int((Double(model.readings.gpuLimitMB) / Double(total) * 100).rounded()) : 0
    }

    /// Includes the current value even when it was set some other way.
    private var gpuChoices: [Int] {
        Array(Set([75, 80, 85] + (currentPercent > 0 ? [currentPercent] : []))).sorted()
    }

    private var gpuPercent: Binding<Int> {
        Binding(get: { currentPercent }, set: { model.setGPULimit(percent: $0 == 0 ? nil : $0) })
    }
}
