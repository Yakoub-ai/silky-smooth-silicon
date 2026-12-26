import AppKit
import SilkyCore

/// Clean Up. The silky command decides what is safe; this only shows it.
extension AppModel {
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
        let result = await cli.run(["clean", "--tsv"] + (findsOldFiles ? ["--files"] : []))
        let rows = CleanItem.parse(result.output)
        cleanItems = rows.filter { $0.group != .blocked }
        blockedFolders = rows.filter { $0.group == .blocked }
        selection = Set(cleanItems.filter(\.recommended).map(\.path))
        if !result.succeeded { message = result.message }
        hasScanned = true
        isScanning = false
    }

    func emptyTrash() async {
        guard !isCleaning else { return }
        isCleaning = true
        let result = await cli.run(["trash", "--empty", "--yes"])
        isCleaning = false
        cleanSummary = nil
        message = result.succeeded || result.status == Command.cancelled ? nil : result.message
        refresh()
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
}
