import SilkyCore
import SwiftUI

struct CleanView: View {
    @ObservedObject var model: AppModel
    @State private var confirming = false
    @State private var emptyingTrash = false

    var body: some View {
        VStack(spacing: 0) {
            if !model.hasScanned {
                ContentUnavailableView { ProgressView() } description: { Text("Looking for old builds and caches…") }
            } else {
                List {
                    ForEach(model.blockedFolders) { blocked($0) }
                    if model.cleanItems.isEmpty { Text("Nothing here worth removing.").foregroundStyle(.secondary) }
                    if !model.findsOldFiles { oldFilesOffer }
                    trashRow
                    section(.large, "Large files", "500 MB or more, anywhere in your home folder. Tick what you don't need. It goes to the Trash.")
                    section(.files, "Old files", "In Downloads and Desktop, not used for 90 days (installers: 14). Tick what you don't need. It goes to the Trash.")
                    section(.temp, "Temporary files", "Left behind by apps and not used for 7 days.")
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
        .confirmationDialog("Empty the Trash?", isPresented: $emptyingTrash) {
            Button("Empty Trash", role: .destructive) { Task { await model.emptyTrash() } }
        } message: {
            Text("Everything in it is deleted permanently.")
        }
    }

    private var trashRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Trash")
                Text("Files here still take up space. macOS will ask you to let Silky use Finder.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open") { model.openTrash() }
            Button("Empty…") { emptyingTrash = true }.disabled(model.isCleaning)
        }
        .padding(.vertical, 4)
    }

    private func count(_ n: Int) -> String { n == 1 ? "1 item" : "\(n) items" }

    private var confirmation: String {
        let files = model.selectedItems.filter { $0.group.goesToTrash }.count
        var parts: [String] = []
        if files < model.selection.count {
            parts.append("Caches, builds and temporary files are deleted permanently. Your next build or download may take longer.")
        }
        if files > 0 { parts.append("\(files == 1 ? "1 file goes" : "\(files) files go") to the Trash.") }
        return parts.joined(separator: " ")
    }

    private var oldFilesOffer: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Look for old and large files too?")
                Text("Finds forgotten downloads and your biggest files. macOS will ask you to allow Downloads, Desktop and Documents.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Look for Files") { model.setFindsOldFiles(true); Task { await model.scan() } }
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
                Button("Empty Trash…") { emptyingTrash = true }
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
