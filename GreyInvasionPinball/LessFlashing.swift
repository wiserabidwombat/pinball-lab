import Foundation
import MediaAccessibility

/// Settings › Easier to see › Less flashing: softens the big light flashes, slows fast-blinking lamps to under three
/// blinks a second and keeps the camera still on big hits (the nudge still moves the table). Until the player chooses,
/// it follows the iPhone's own Dim Flashing Lights setting. Launch argument for testing: `-lessFlashing YES`.
enum LessFlashing {
    static let key = "lessFlashing"

    /// Read many times a frame, so it's kept here; the Settings switch updates it.
    nonisolated(unsafe) static var on: Bool = saved

    static var saved: Bool {
        let d = UserDefaults.standard
        return d.object(forKey: key) == nil ? MADimFlashingLightsEnabled() : d.bool(forKey: key)
    }

    /// Changes per second for a blinking lamp (two changes = one blink): half speed and never above 5 when on.
    static func blink(_ perSecond: Double, calm: Double? = nil) -> Double {
        on ? calm ?? min(perSecond / 2, 5) : perSecond
    }

    /// `normal`, or `calm` when the setting is on.
    static func pick<T>(_ normal: T, _ calm: T) -> T { on ? calm : normal }
}
