import Darwin
import Foundation

/// Memory used by an app together with all of its helper processes.
public struct AppMemory: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// nil for background programs that aren't part of an app.
    public let appPath: String?
    public let bytes: Int64
    public let processes: Int

    public static func current(limit: Int = 12) -> [AppMemory] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let found = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var usage: [(path: String, bytes: Int64)] = []
        for pid in pids.prefix(max(0, Int(found))) where pid > 0 {
            var info = rusage_info_v2()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
            }
            // Other users' processes can't be read, or quit, by this app.
            guard status == 0 else { continue }
            var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
            guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { continue }
            usage.append((String(cString: buffer), Int64(info.ri_phys_footprint)))
        }
        return Array(group(usage).prefix(limit))
    }

    static func appPath(of executable: String) -> String? {
        guard let range = executable.range(of: ".app/") else { return nil }
        return String(executable[..<range.lowerBound]) + ".app"
    }

    public static func group(_ usage: [(path: String, bytes: Int64)]) -> [AppMemory] {
        Dictionary(grouping: usage) { appPath(of: $0.path) ?? $0.path }.map { key, items in
            let isApp = key.hasSuffix(".app") && appPath(of: key + "/") == key
            let file = (key as NSString).lastPathComponent
            return AppMemory(id: key, name: isApp ? String(file.dropLast(4)) : file, appPath: isApp ? key : nil,
                             bytes: items.reduce(0) { $0 + $1.bytes }, processes: items.count)
        }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }
    }
}
