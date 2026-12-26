import SilkyCore
import SwiftUI

struct TuneUpView: View {
    @ObservedObject var model: AppModel
    @State private var confirmingHistory = false
    private let workspace = NSWorkspace.shared

    var body: some View {
        Form {
            Section("Battery and background work") {
                ForEach(model.spotlight.filter(\.isIndexed)) { folder in
                    checkRow(false, "Spotlight indexes \((folder.path as NSString).abbreviatingWithTildeInPath)",
                        "Each build makes Spotlight work again. Click Search Privacy at the bottom of the settings page, then drag the folder in from Finder.") {
                        Button("Exclude…") { model.excludeFromSpotlight(folder) }
                    }
                }
                if !model.spotlight.isEmpty && !model.spotlight.contains(where: \.isIndexed) {
                    checkRow(true, "Spotlight skips your project folders", "Builds won't trigger indexing.") {}
                }
                if model.capabilities.iCloudDocuments {
                    checkRow(false, "iCloud syncs Desktop and Documents", "Projects stored there upload on every build. Keep them in another folder, such as ~/Code.") {}
                }
                checkRow(nil, "Login items", "Fewer apps at login means a faster start and less running in the background.") {
                    Button("Review…") { model.open(.loginItems) }
                }
                checkRow(nil, "Leftover developer tools", "Stops abandoned test browsers\(model.capabilities.simulators ? " and running iOS Simulators" : "").") {
                    Button("Stop") { model.stopLeftovers() }.disabled(model.isSwitching)
                }
                if workspace.urlForApplication(withBundleIdentifier: "com.google.Chrome") != nil {
                    checkRow(nil, "Chrome Memory Saver", "In Chrome, open Settings, then Performance, and turn on Memory Saver.") {}
                }
                if workspace.urlForApplication(withBundleIdentifier: "com.docker.docker") != nil {
                    checkRow(nil, "Docker Desktop", "Keeps memory reserved while open. Quit it when you're not using containers.") {}
                }
            }
            Section("Graphics") {
                checkRow(workspace.accessibilityDisplayShouldReduceTransparency ? true : nil, "Reduce transparency", "Solid backgrounds are less work for the graphics chip.") {
                    Button("Open…") { model.open(.display) }
                }
                checkRow(workspace.accessibilityDisplayShouldReduceMotion ? true : nil, "Reduce motion", "Fewer animations. Mostly a matter of taste.") {
                    Button("Open…") { model.open(.display) }
                }
            }
            Section("Storage") {
                checkRow(model.readings.diskFree >= 60_000_000_000, "\(model.readings.diskFree.fileSize) free",
                    "Keep 60 GB or more free, so macOS has room when memory fills up.") {
                    Button("Clean Up") { model.pane = .clean }
                }
                checkRow(nil, "Apps you don't use", "See when each app was last opened, and uninstall it.") {
                    Button("Uninstall Apps") { model.pane = .apps }
                }
                checkRow(nil, "Apple Intelligence", "Its models take several gigabytes. Turn it off if you don't use it.") {
                    Button("Open…") { model.open(.intelligence) }
                }
                checkRow(nil, "System storage", "iPhone backups and what else uses space.") {
                    Button("Open…") { model.open(.storage) }
                }
                if let days = model.capabilities.claudeHistoryDays {
                    checkRow(days <= 7, "Claude Code keeps \(days) days of chat history", "Seven days saves space. Older chats are deleted for good.") {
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
