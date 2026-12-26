import SilkyCore
import SwiftUI

/// Installed apps, with an uninstaller that also takes an app's leftover files.
struct AppsView: View {
    @ObservedObject var model: AppModel
    @State private var removing: CleanItem?
    @State private var plan = CleanSummary("")

    private var paths: String {
        plan.trashedPaths.map { ($0 as NSString).abbreviatingWithTildeInPath }.joined(separator: "\n")
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.installedApps.isEmpty {
                ContentUnavailableView { ProgressView() } description: { Text("Looking for apps…") }
            } else {
                List(model.installedApps) { app in
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.title)
                            Text(app.blocker == nil ? app.note : "Open now. Quit it first.").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(app.bytes.fileSize).monospacedDigit().foregroundStyle(.secondary)
                        Button("Uninstall…") {
                            Task {
                                plan = await model.planRemoval(of: app)
                                removing = app
                            }
                        }
                        .disabled(app.blocker != nil || model.isCleaning)
                        .accessibilityLabel("Uninstall \(app.title)")
                    }
                    .padding(.vertical, 2)
                    .help(app.path)
                }
            }
            Divider()
            HStack {
                if model.isCleaning { ProgressView().controlSize(.small) }
                Text(model.appSummary ?? "If an app has its own uninstaller, use that instead. Apple's apps aren't listed.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Open Trash") { model.openTrash() }
            }
            .padding(12)
        }
        .task { await model.loadInstalledApps() }
        .confirmationDialog("Uninstall \(removing?.title ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { app in
            Button("Move to Trash", role: .destructive) { Task { await model.remove(app) } }
        } message: { _ in
            Text("These go to the Trash (\(plan.trashedBytes.fileSize)):\n\n\(paths)\n\nmacOS may ask you to allow this.")
        }
    }
}
