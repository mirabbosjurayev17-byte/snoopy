import Foundation
import IOKit.ps

/// Power source + CPU topology helpers.
enum PowerSource {
    static func isOnBattery() -> Bool {
        guard let type = IOPSGetProvidingPowerSourceType(nil)?.takeRetainedValue() as String? else { return false }
        return type == kIOPSBatteryPowerValue
    }

    static func performanceCores() -> Int {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let name = "hw.perflevel0.physicalcpu"
        if sysctlbyname(name, &value, &size, nil, 0) == 0, value > 0 { return Int(value) }
        let total = ProcessInfo.processInfo.activeProcessorCount
        return max(1, total / 2)
    }

    /// tinyasr threads: up to 4, scaled from performance cores (M1 Pro 8P → 4).
    static func recommendedThreads() -> UInt32 {
        UInt32(min(max(2, performanceCores()), 4))
    }

    /// Effective live-session settings considering manual fast mode and battery saver.
    static func effectiveMode(fastMode: Bool, powerSaver: Bool) -> (beam: UInt32, lowCPU: Bool, onBattery: Bool) {
        let battery = isOnBattery()
        let saver = battery && powerSaver
        return (beam: (fastMode || saver) ? 1 : 4, lowCPU: saver, onBattery: battery)
    }
}
