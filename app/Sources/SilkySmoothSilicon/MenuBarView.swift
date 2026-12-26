import SilkyCore
import SwiftUI

extension Int64 {
    var fileSize: String { formatted(.byteCount(style: .file)) }
    var memorySize: String { formatted(.byteCount(style: .memory)) }
}

struct MenuBarView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            VStack(alignment: .leading, spacing: 10) {
                ForEach(model.sources) { ModeRow(model: model, source: $0) }
                if !model.isRecommended {
                    Button("Use Recommended Settings") { model.applyRecommended() }
                        .disabled(model.isSwitching)
                        .help(model.readings.hasBattery ? "Battery mode on battery, Performance when plugged in" : "Performance mode")
                }
            }
            if model.capabilities.permissions != .on { permissionsHint }
            Divider()
            readings
            Divider()
            Toggle(isOn: $model.keepAwake) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Keep Awake")
                    Text(keepAwakeNote).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            HStack(spacing: 8) {
                paneButton(.clean)
                paneButton(.memory)
                paneButton(.tuneUp)
            }
            if let version = model.updateVersion {
                HStack {
                    Label("Version \(version) is available", systemImage: "arrow.down.circle.fill").font(.callout)
                    Spacer()
                    Button(model.isUpdating ? "Updating…" : "Update") { model.installUpdate() }
                        .controlSize(.small)
                        .disabled(model.isUpdating)
                }
            }
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Settings…") { model.show(.settings) }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 340)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: model.liveMode.symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.title(of: model.liveMode)).font(.headline)
                Text(powerSummary).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if model.isSwitching { ProgressView().controlSize(.small) }
        }
    }

    private var powerSummary: String {
        let r = model.readings
        guard r.hasBattery else { return "Desktop Mac" }
        var parts = ["\(r.batteryPercent)%"]
        let time = r.minutesRemaining.map { "\($0 / 60):" + String(format: "%02d", $0 % 60) }
        if r.source == .battery {
            parts.append(time.map { "\($0) left" } ?? "on battery")
            if let watts = r.batteryWatts { parts.append(String(format: "using %.1f W", watts)) }
        } else {
            parts.append(r.isCharging ? time.map { "full in \($0)" } ?? "charging" : "plugged in")
        }
        return parts.joined(separator: " · ")
    }

    private var keepAwakeNote: String {
        if model.keepAwake && model.readings.source == .battery { return "Paused until you plug in" }
        return "For long tasks. The display can still turn off."
    }

    private var permissionsHint: some View {
        HStack {
            Text(model.capabilities.permissions == .outdated
                 ? "The password-free rule needs a security update."
                 : "Tired of typing your password to switch?")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(model.capabilities.permissions == .outdated ? "Update" : "Set Up") { model.setPermissions(true) }
                .controlSize(.small)
                .disabled(model.isSwitching)
        }
    }

    private var readings: some View {
        let r = model.readings
        return VStack(spacing: 8) {
            meter("Memory", detail: "\(r.memoryUsed.memorySize) of \(r.memoryTotal.memorySize)",
                  value: Double(r.memoryUsed), total: Double(r.memoryTotal),
                  color: r.memoryPressure == .critical ? .red : r.memoryPressure == .elevated ? .yellow : .green,
                  status: r.memoryPressure == .critical ? "Very full" : r.memoryPressure == .elevated ? "Getting full" : nil)
            meter("Storage", detail: "\(r.diskFree.fileSize) free",
                  value: Double(r.diskTotal - r.diskFree), total: Double(r.diskTotal),
                  color: r.diskFree < 20_000_000_000 ? .red : r.diskFree < 60_000_000_000 ? .yellow : .green, status: nil)
            if r.thermalState != .nominal {
                Label(r.thermalState == .fair ? "Warm" : "Hot: macOS is slowing this Mac down to cool it",
                      systemImage: "thermometer.medium")
                    .font(.caption)
                    .foregroundStyle(r.thermalState == .fair ? Color.secondary : Color.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func meter(_ title: String, detail: String, value: Double, total: Double, color: Color, status: String?) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                if let status { Text(status).foregroundStyle(.secondary) }
                Spacer()
                Text(detail).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout)
            ProgressView(value: min(value, total), total: max(total, 1)).tint(color)
        }
        .accessibilityElement(children: .combine)
    }

    private func paneButton(_ pane: Pane) -> some View {
        Button { model.show(pane) } label: {
            VStack(spacing: 4) {
                Image(systemName: pane.symbol).font(.title3).frame(height: 20)
                Text(pane.rawValue).font(.caption)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The mode for one power source, as macOS stores it.
struct ModeRow: View {
    @ObservedObject var model: AppModel
    let source: PowerSource

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if model.readings.hasBattery {
                HStack(spacing: 5) {
                    Text(source == .battery ? "On battery" : "Plugged in").font(.callout)
                    if model.readings.source == source {
                        Text("Now").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.tint.opacity(0.2), in: Capsule())
                    }
                }
            }
            HStack(spacing: 6) {
                ForEach(model.modes(for: source)) { mode in
                    let selected = model.mode(for: source) == mode
                    Button { model.apply(mode, on: source) } label: {
                        Label(model.title(of: mode), systemImage: mode.symbol)
                            .labelStyle(.titleAndIcon)
                            .font(.caption.weight(selected ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(selected ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.quaternary.opacity(0.5)),
                                        in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(help(for: mode))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .disabled(model.isSwitching)
        }
    }

    private func help(for mode: PowerMode) -> String {
        switch mode {
        case .battery: return "Low Power Mode: longest battery life, least heat"
        case .balanced: return "Apple's default settings"
        case .performance:
            let speed = model.capabilities.highPower ? "High Power Mode: full speed for long tasks" : "Full speed"
            return source == .ac ? speed + ". This Mac won't sleep by itself." : speed
        }
    }
}
