import Foundation

/// One row of `silky clean --tsv`.
public struct CleanItem: Identifiable, Equatable, Sendable {
    public enum Group: String, CaseIterable, Sendable { 
        case caches, projects
        /// Personal files, which go to the Trash instead of being deleted.
        case files, large
        /// Left behind by apps in the temporary folder.
        case temp
        /// Rows of `silky apps --tsv`, which use the same format.
        case apps
        /// Not cleanable: a folder that macOS keeps Silky out of.
        case blocked

        public var goesToTrash: Bool { self == .files || self == .large }
    }

    public let path: String
    public let bytes: Int64
    public let recommended: Bool
    public let group: Group
    public let title: String
    public let note: String
    /// The app that has to be closed before this can be cleaned.
    public let blocker: String?
    public var id: String { path }

    public static func parse(_ text: String) -> [CleanItem] {
        text.split(separator: "\n").compactMap { line in
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count == 7, f[0].hasPrefix("/"), let kb = Int64(f[1]), let group = Group(rawValue: f[3]) else { return nil }
            return CleanItem(path: f[0], bytes: kb * 1024, recommended: f[2] == "1" && f[6].isEmpty,
                             group: group, title: f[4], note: f[5], blocker: f[6].isEmpty ? nil : f[6])
        }
    }
}

/// The outcome of `silky clean --paths-from-stdin`.
public struct CleanSummary: Equatable, Sendable {
    public var freedBytes: Int64 = 0
    public var removed = 0
    /// Went to the Trash, or would in a dry run. Takes up space until it's emptied.
    public var trashedBytes: Int64 = 0
    public var trashed = 0
    public var trashedPaths: [String] = []
    public var problems: [String] = []

    public init(_ text: String) {
        for line in text.split(separator: "\n") {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count == 4 else { continue }
            let bytes = (Int64(f[1]) ?? 0) * 1024
            if f[0] == "trashed" || f[0] == "would-remove" {
                trashed += 1
                trashedBytes += bytes
                trashedPaths.append(f[2])
                continue
            }
            freedBytes += bytes
            if f[0] == "removed" {
                removed += 1
            } else {
                problems.append("\((f[2] as NSString).lastPathComponent): \(f[3])")
            }
        }
    }
}

/// One row of `silky spotlight --tsv`.
public struct SpotlightFolder: Identifiable, Equatable, Sendable {
    public let path: String
    public let isIndexed: Bool
    public var id: String { path }

    public static func parse(_ text: String) -> [SpotlightFolder] {
        text.split(separator: "\n").compactMap { line in
            let f = line.split(separator: "\t").map(String.init)
            guard f.count == 2, f[1] == "indexed" || f[1] == "excluded" else { return nil }
            return SpotlightFolder(path: f[0], isIndexed: f[1] == "indexed")
        }
    }
}
