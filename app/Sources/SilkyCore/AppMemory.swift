import Darwin
import Foundation

/// Memory used by an app together with all of its helper processes.
public struct AppMemory: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// nil for background programs that aren't part of an app.
    public let appPath: String?
    public let bytes: Int64
    public let processes: [pid_t]
    /// Processor time used since the processes started.
    public let cpuSeconds: Double

    /// Background programs you installed or started. Never parts of macOS.
    public var canStop: Bool {
        appPath == nil && !["/System/", "/usr/libexec/", "/usr/sbin/", "/usr/bin/", "/bin/", "/sbin/", "/Library/Apple/"].contains { id.hasPrefix($0) }
    }

    /// Asks each process to finish, after checking that it is still this program.
    public func stop() {
        for pid in processes where Self.path(of: pid) == id { kill(pid, SIGTERM) }
    }

    static func path(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
    }

    public static func current() -> [AppMemory] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let found = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var clock = mach_timebase_info()
        mach_timebase_info(&clock)
        var usage: [Usage] = []
        for pid in pids.prefix(max(0, Int(found))) where pid > 0 {
            var info = rusage_info_v2()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
            }
            // Other users' processes can't be read, or quit, by this app.
            guard status == 0 else { continue }
            guard let path = path(of: pid) else { continue }
            let ticks = Double(info.ri_user_time + info.ri_system_time)
            usage.append((path, Int64(info.ri_phys_footprint), pid, ticks * Double(clock.numer) / Double(clock.denom) / 1e9))
        }
        return group(usage)
    }

    public typealias Usage = (path: String, bytes: Int64, pid: pid_t, cpuSeconds: Double)

    static func appPath(of executable: String) -> String? {
        guard let range = executable.range(of: ".app/") else { return nil }
        return String(executable[..<range.lowerBound]) + ".app"
    }

    public static func group(_ usage: [Usage]) -> [AppMemory] {
        Dictionary(grouping: usage) { appPath(of: $0.path) ?? $0.path }.map { key, items in
            let isApp = key.hasSuffix(".app") && appPath(of: key + "/") == key
            let file = (key as NSString).lastPathComponent
            return AppMemory(id: key, name: isApp ? String(file.dropLast(4)) : file, appPath: isApp ? key : nil,
                             bytes: items.reduce(0) { $0 + $1.bytes }, processes: items.map(\.pid),
                             cpuSeconds: items.reduce(0) { $0 + $1.cpuSeconds })
        }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }
    }
}
