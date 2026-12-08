import Foundation

/// When Pulse stops downloading to spare a nearly empty band, and when it starts again (docs/METRICS.md §15, "Low battery").
///
/// Below `pausePercent` and not charging, no new download starts. A download already running finishes: nothing is acked before
/// it is saved, so a band that runs flat in the middle loses nothing. The connection stays open, the heartbeat keeps Pulse
/// awake, and at every pull time Pulse reads only the battery. Charging, or back at `pausePercent`, the download starts at once.
///
/// Until 2026-12-08 the pause also hung up and asked again 20 minutes later. iOS doesn't run that timer while Pulse is in the
/// background, and with the connection gone nothing else woke Pulse: on 2026-12-06 the band went under 5% at 15:28 and nothing
/// synced for two days, charged or not.
public enum LowBatteryPause {
    /// Below this band battery, and not charging, downloads pause.
    public static let pausePercent = 5.0

    /// Too low to download: under `pausePercent` and not known to be charging. An unknown battery is not low.
    public static func isLow(_ percent: Double?, charging: Bool?) -> Bool {
        guard let percent else { return false }
        return percent < pausePercent && charging != true
    }
}

/// Is the band on the charger, judged from its battery readings when it doesn't say so itself (its CHARGING_ON / CHARGING_OFF
/// events and the flag in its BATTERY_LEVEL events win). GET_BATTERY_LEVEL has no charging flag, so a nearly empty band on the
/// charger looked like one that wasn't, and paused.
///
/// Charging once a reading is 1% or more above the lowest one before it; not charging once a reading is 1% or more below the
/// highest one since. Until 2026-12-08 one rise of 1% counted as charging for the rest of the connection, which now lasts days.
public struct ChargingGuess: Sendable, Equatable {
    public private(set) var isCharging = false
    /// The lowest reading while not charging, the highest while charging.
    private var reference: Double?

    /// - Parameter lastReading: the band's last stored reading (from an earlier connection), to compare the first one with.
    public init(lastReading: Double? = nil) {
        reference = lastReading
    }

    /// A new battery reading. Returns whether the band now looks like it is charging.
    @discardableResult
    public mutating func add(_ percent: Double) -> Bool {
        guard let before = reference else {
            reference = percent
            return isCharging
        }
        if isCharging {
            if percent <= before - 1 {
                isCharging = false
                reference = percent
            } else {
                reference = max(before, percent)
            }
        } else {
            if percent >= before + 1 {
                isCharging = true
                reference = percent
            } else {
                reference = min(before, percent)
            }
        }
        return isCharging
    }
}
