import Foundation
import IOKit.pwr_mgt

/// Holds off automatic sleep. macOS drops the hold by itself if the app quits.
@MainActor
final class KeepAwake {
    private var assertion: IOPMAssertionID = 0
    private(set) var isActive = false

    func set(_ active: Bool) {
        guard active != isActive else { return }
        if active {
            isActive = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Silky Smooth Silicon: Keep Awake" as CFString,
                &assertion
            ) == kIOReturnSuccess
        } else {
            IOPMAssertionRelease(assertion)
            isActive = false
        }
    }
}
