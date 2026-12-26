import SilkyCore
import SwiftUI

struct MainView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: Binding(get: { model.pane }, set: { if let pane = $0 { model.pane = pane } })) {
                Label($0.rawValue, systemImage: $0.symbol).tag($0)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(170)
        } detail: {
            PaneContent(model: model)
                // macOS uses this as the window title. "Settings" collides with System Settings.
                .navigationTitle(model.pane == .settings ? "Silky Smooth Silicon" : model.pane.rawValue)
                .id(model.pane)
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
            case .apps: AppsView(model: model)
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

/// status: true is done, false needs attention, nil is only a suggestion.
@MainActor
func checkRow(_ status: Bool?, _ title: String, _ detail: String, @ViewBuilder action: () -> some View) -> some View {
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
