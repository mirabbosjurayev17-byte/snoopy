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
    /// Battery saver only reduces parallelism; it never lowers the accuracy beam.
    static func recommendedThreads(powerSaver: Bool = false, onBattery: Bool = isOnBattery()) -> UInt32 {
        let normal = min(max(2, performanceCores()), 4)
        if powerSaver && onBattery { return UInt32(min(2, normal)) }
        return UInt32(normal)
    }

    /// Effective live-session settings. Fast mode is explicit; battery saver only affects threads.
    static func effectiveMode(fastMode: Bool, powerSaver: Bool) -> (beam: UInt32, lowCPU: Bool, onBattery: Bool) {
        let battery = isOnBattery()
        return (beam: fastMode ? 1 : 4, lowCPU: false, onBattery: battery)
    }
}
