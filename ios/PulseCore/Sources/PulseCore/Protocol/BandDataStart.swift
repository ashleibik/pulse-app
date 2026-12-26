import Foundation

/// Where the owner's data on their band starts, for a new install of Pulse.
///
/// The band was bought used. On the day the owner first paired it in Pulse, everything it held was the previous owner's, and
/// was dropped during the download and acked, which cleared it from the band. Since then the band holds only the owner's records.
public enum BandDataStart {
    /// The day the owner first paired their band in Pulse.
    public static let ownerFirstPairing = DateComponents(year: 2026, month: 11, day: 17)

    /// The "Your data starts" date a new install sets when it first pairs: the start of the owner's first pairing day (or of
    /// today, if that is earlier). Records older than it are dropped and acked, which erases them from the band.
    ///
    /// Until 2026-12-26 a new install used the start of the day it paired. On 2026-12-26 Pulse's free signing had run out
    /// 11 days earlier and Sideloadly refused the app's old App ID, so Pulse had to go in as a second, empty app. Pairing it
    /// would have dropped every unsynced day on the band as the previous owner's, and erased them from it.
    public static func forFirstPairing(at now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(from: ownerFirstPairing) else { return today }
        return min(calendar.startOfDay(for: first), today)
    }
}
