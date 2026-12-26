import Foundation

public enum PowerMode: String, CaseIterable, Identifiable, Sendable {
    case battery, balanced, performance
    public var id: String { rawValue }
}

public enum PowerSource: String, CaseIterable, Identifiable, Sendable {
    case battery, ac
    public var id: String { rawValue }
}

/// The output of `pmset -g custom`: one set of values per power source.
public struct PowerProfiles: Equatable, Sendable {
    public private(set) var values: [PowerSource: [String: Int]] = [:]

    public init(_ text: String) {
        var section: PowerSource?
        for line in text.split(separator: "\n") {
            if !line.hasPrefix(" "), line.hasSuffix(":") {
                switch line {
                case "Battery Power:": section = .battery
                case "AC Power:": section = .ac
                default: section = nil
                }
                continue
            }
            let words = line.split(whereSeparator: \.isWhitespace)
            if let section, words.count >= 2, let value = Int(words[1]) {
                values[section, default: [:]][String(words[0])] = value
            }
        }
    }

    public func mode(for source: PowerSource, highPower: Bool) -> PowerMode? {
        guard let profile = values[source] else { return nil }
        switch profile["powermode"] ?? profile["lowpowermode"] ?? 0 {
        case 1: return .battery
        case 2: return .performance
        default:
            // Without High Power Mode, Performance means "never sleeps".
            return !highPower && source == .ac && profile["sleep"] == 0 ? .performance : .balanced
        }
    }
}

/// Key and value lines from `silky capabilities`.
public struct Capabilities: Equatable, Sendable {
    public enum Permissions: String, Sendable { case on, outdated, off }

    public var hasBattery = false
    public var highPower = false
    public var gpuLimitAdjustable = false
    public var simulators = false
    public var permissions = Permissions.off
    /// nil when Claude Code is not used on this Mac.
    public var claudeHistoryDays: Int?
    public var iCloudDocuments = false

    public init() {}

    public init(_ text: String) {
        var facts: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            if parts.count == 2 { facts[parts[0]] = parts[1] }
        }
        hasBattery = facts["has_battery"] == "1"
        highPower = facts["high_power"] == "1"
        gpuLimitAdjustable = facts["gpu_limit"].flatMap(Int.init) != nil
        simulators = facts["simulators"] == "1"
        permissions = facts["permissions"].flatMap(Permissions.init) ?? .off
        iCloudDocuments = facts["icloud_documents"] == "1"
        switch facts["claude_days"] {
        case nil, "absent": claudeHistoryDays = nil
        case "default": claudeHistoryDays = 30
        case let days?: claudeHistoryDays = Int(days)
        }
    }
}
