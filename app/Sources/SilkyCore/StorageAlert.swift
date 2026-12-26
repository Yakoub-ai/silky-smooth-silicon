import Foundation

public enum StorageAlert {
    /// macOS needs room for updates and for memory that overflows to storage.
    public static let limit: Int64 = 20_000_000_000

    /// At most one alert a day.
    public static func isDue(free: Int64, last: Date?, now: Date) -> Bool {
        guard free > 0, free < limit else { return false }
        return last.map { now.timeIntervalSince($0) > 86_400 } ?? true
    }
}
