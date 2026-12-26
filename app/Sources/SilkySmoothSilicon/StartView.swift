import SilkyCore
import SwiftUI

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
                checkRow(done(model.isRecommended), "Use the recommended power modes",
                    model.readings.hasBattery
                        ? "Saves energy on battery, full speed when plugged in.\(passwordNote)"
                        : "Full speed, and the Mac doesn't sleep by itself.\(passwordNote)") {
                    if !model.isRecommended { Button("Use") { model.applyRecommended() }.disabled(model.isSwitching) }
                }
                checkRow(model.capabilities.permissions == .outdated ? false : done(model.capabilities.permissions == .on),
                    "Switch modes without a password", "Asks for your password one last time. Covers only power modes and the GPU memory limit.") {
                    if model.capabilities.permissions != .on {
                        Button(model.capabilities.permissions == .outdated ? "Update" : "Allow") { model.setPermissions(true) }
                            .disabled(model.isSwitching)
                    }
                }
                checkRow(done(model.launchAtLogin), "Open Silky when you log in", "macOS may ask you to approve it under Login Items.") {
                    if !model.launchAtLogin { Button("Turn On") { model.setLaunchAtLogin(true) } }
                }
                checkRow(done(model.alertsOn), "Get alerts", "Tells you when storage runs low or a new version is out. macOS asks to allow notifications.") {
                    if !model.alertsOn { Button("Turn On") { model.setAlerts(true) } }
                }
                checkRow(nil, "Free up space",
                    "Lists old builds and caches. macOS may ask to allow Documents, because projects are often there. Nothing is deleted until you confirm.") {
                    Button("Clean Up") { model.pane = .clean }
                }
                checkRow(nil, "Reduce background work", "Checks Spotlight, login items and visual effects.") {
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
