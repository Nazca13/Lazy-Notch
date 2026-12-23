import AppKit
import IOKit.ps

/// Inputs for calm mode: the system "Reduce motion" setting and whether the Mac runs on battery.
enum PowerState {
    static var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else {
            return false
        }
        return (type as String) == kIOPSBatteryPowerValue
    }

    static var systemReducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Calm mode: no spinning record, still visualizer, lighter lyric animation.
    static func shouldReduceMotion(calmOnBattery: Bool, onBattery: Bool, systemReduceMotion: Bool) -> Bool {
        systemReduceMotion || (calmOnBattery && onBattery)
    }
}
