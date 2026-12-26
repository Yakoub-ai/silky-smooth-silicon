import SilkyCore
import SwiftUI

struct MemoryView: View {
    @ObservedObject var model: AppModel
    @State private var confirmingIdle = false
    @State private var stopping: AppMemory?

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
            if !model.idleApps.isEmpty {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Not used for \(AppActivity.idleHours) hours or more")
                        Text(idleNames).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Quit \(model.idleApps.count == 1 ? "App" : "\(model.idleApps.count) Apps")…") { confirmingIdle = true }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            Divider()
            // Not a List: in this split view a second List hides the sidebar and scrolls this pane.
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.apps) { app in
                        appRow(app)
                        Divider()
                    }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                await model.loadApps()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .confirmationDialog("Quit apps you're not using?", isPresented: $confirmingIdle) {
            Button("Quit \(idleNames)") { model.quitIdleApps() }
        } message: {
            Text("Apps with unsaved work ask you to save first.")
        }
        .confirmationDialog("Stop \(stopping?.name ?? "")?", isPresented: Binding(get: { stopping != nil }, set: { if !$0 { stopping = nil } }), presenting: stopping) { app in
            Button("Stop", role: .destructive) { model.stop(app) }
        } message: { app in
            Text("\(app.id)\n\nThis is a background program, and it can't ask you to save. Stop it only if you know what it does.")
        }
    }

    private func appRow(_ app: AppMemory) -> some View {
        let running = model.runningApp(app)
        return HStack(spacing: 10) {
            Image(nsImage: app.appPath.map { NSWorkspace.shared.icon(forFile: $0) } ?? NSWorkspace.shared.icon(for: .unixExecutable))
                .resizable().frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                if let detail = detail(app) { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Text(app.bytes.memorySize).monospacedDigit().foregroundStyle(.secondary)
            if running != nil {
                Button("Quit") { model.quit(app) }.accessibilityLabel("Quit \(app.name)")
            } else if app.canStop {
                Button("Stop…") { stopping = app }.accessibilityLabel("Stop \(app.name)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var idleNames: String { model.idleApps.map(\.name).formatted(.list(type: .and)) }

    private func detail(_ app: AppMemory) -> String? {
        var parts: [String] = []
        if let hours = model.idleHours(app), hours >= 1 { parts.append("Not used for \(hours) h") }
        if app.processes.count > 1 { parts.append("\(app.processes.count) processes") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private var headline: String {
        switch model.readings.memoryPressure {
        case .normal: return "Memory is fine"
        case .elevated: return "Memory is getting full. Quit an app you're not using."
        case .critical: return "Memory is very full. Quit a large app below to speed things up."
        }
    }
}
