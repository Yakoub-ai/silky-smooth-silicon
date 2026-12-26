import Darwin
import Foundation
import IOKit
import IOKit.ps

public enum MemoryPressure: Int, Sendable { case normal = 1, elevated = 2, critical = 4 }

/// Live readings straight from the system. No programs are started, so
/// watching the Mac doesn't cost it battery.
public struct Readings: Sendable {
    public var source = PowerSource.ac
    public var hasBattery = false
    public var batteryPercent = 0
    public var isCharging = false
    public var minutesRemaining: Int?
    /// Power leaving the battery. nil while plugged in.
    public var batteryWatts: Double?
    public var batteryHealthPercent: Int?
    public var batteryCycles: Int?

    public var memoryTotal: Int64 = 0
    public var memoryUsed: Int64 = 0
    public var memoryPressure = MemoryPressure.normal
    public var swapUsed: Int64 = 0

    public var diskFree: Int64 = 0
    public var diskTotal: Int64 = 0
    public var gpuLimitMB = 0
    public var thermalState = ProcessInfo.ThermalState.nominal

    public init() {}

    public static func current() -> Readings {
        var r = Readings()
        r.readBattery()
        r.readMemory()
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let v = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
            r.diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
            r.diskTotal = Int64(v.volumeTotalCapacity ?? 0)
        }
        r.gpuLimitMB = Int(integer("iogpu.wired_limit_mb") ?? 0)
        r.thermalState = ProcessInfo.processInfo.thermalState
        return r
    }

    private mutating func readBattery() {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        if let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?, type == kIOPSBatteryPowerValue {
            source = .battery
        }
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for item in list {
            guard let d = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            hasBattery = true
            let now = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            batteryPercent = max > 0 ? now * 100 / max : 0
            isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
            let key = source == .battery ? kIOPSTimeToEmptyKey : kIOPSTimeToFullChargeKey
            if let minutes = d[key] as? Int, minutes > 0, source == .battery || isCharging { minutesRemaining = minutes }
        }
        // A UPS on a desktop Mac also reports "battery power".
        if !hasBattery { source = .ac; return }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        func number(_ key: String) -> NSNumber? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber
        }
        batteryCycles = number("CycleCount")?.intValue
        let capacity = number("NominalChargeCapacity") ?? number("AppleRawMaxCapacity")
        if let capacity = capacity?.intValue, let design = number("DesignCapacity")?.intValue, design > 0 {
            batteryHealthPercent = min(100, Int((Double(capacity) / Double(design) * 100).rounded()))
        }
        // Discharge is a negative number stored as unsigned; int64Value keeps the sign.
        if source == .battery, let ma = number("InstantAmperage")?.int64Value, let mv = number("Voltage")?.int64Value, ma < 0 {
            batteryWatts = Double(-ma) * Double(mv) / 1_000_000
        }
    }

    /// Adds up memory the way Activity Monitor's "Memory Used" does.
    private mutating func readMemory() {
        memoryTotal = Int64(ProcessInfo.processInfo.physicalMemory)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        if result == KERN_SUCCESS {
            let app = Int64(stats.internal_page_count) - Int64(stats.purgeable_count)
            let pages = max(0, app) + Int64(stats.wire_count) + Int64(stats.compressor_page_count)
            memoryUsed = min(memoryTotal, pages * Int64(getpagesize()))
        }
        memoryPressure = Self.integer("kern.memorystatus_vm_pressure_level").flatMap { MemoryPressure(rawValue: Int($0)) } ?? .normal
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { swapUsed = Int64(swap.xsu_used) }
    }

    private static func integer(_ name: String) -> Int64? {
        var value: Int64 = 0
        var size = MemoryLayout<Int64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return size == 4 ? Int64(Int32(truncatingIfNeeded: value)) : value
    }
}
