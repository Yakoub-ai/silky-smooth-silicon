import SilkyCore
import SwiftUI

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
                Toggle(isOn: Binding(get: { model.alertsOn }, set: { model.setAlerts($0) })) {
                    Text("Alerts")
                    Text("When less than \(StorageAlert.limit.fileSize) is free, or a new version is out.")
                }
            }
            Section("Updates") {
                Toggle(isOn: $model.checksForUpdates) {
                    Text("Check for updates every day")
                    Text("Asks GitHub for the latest version number. Nothing about you or your Mac is sent.")
                }
                LabeledContent {
                    if model.updateVersion != nil {
                        Button("Update Now") { model.installUpdate() }.disabled(model.isUpdating)
                    } else {
                        Button("Check Now") { Task { await model.checkForUpdate(manual: true) } }.disabled(model.isUpdating)
                    }
                } label: {
                    Text("Version \(model.version)")
                    if let status = model.updateStatus { Text(status) }
                }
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
                    Text("Documents, Downloads and Desktop. macOS asks the first time each is needed.")
                }
                Toggle("Look for old and large files", isOn: Binding(get: { model.findsOldFiles }, set: { model.setFindsOldFiles($0) }))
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
