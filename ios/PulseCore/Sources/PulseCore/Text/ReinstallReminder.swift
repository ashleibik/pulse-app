import Foundation

/// The reminder to install Pulse again before its free signing runs out (DESIGN.md §4b-15). A free Apple ID signs the app for
/// 7 days; after that iOS won't open it until it is installed again (with the same bundle ID, all its data stays).
public enum ReinstallReminder {

    /// The signing profile's end date. `profile` is the app's `embedded.mobileprovision`: a signed file with a readable
    /// XML plist inside. nil when there is none (not sideloaded) or it can't be read.
    public static func expiration(profile: Data) -> Date? {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                  from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }

    /// When to remind: 10:00 two days before the end, 10:00 the day before and 19:00 the day before, by the phone's calendar.
    /// Only the ones still ahead of `now` and at least an hour before the end.
    public static func reminderDates(expiry: Date, now: Date, calendar: Calendar = .current) -> [Date] {
        let endDay = calendar.startOfDay(for: expiry)
        let slots: [(daysBefore: Int, hour: Int)] = [(2, 10), (1, 10), (1, 19)]
        return slots.compactMap { slot in
            guard let day = calendar.date(byAdding: .day, value: -slot.daysBefore, to: endDay),
                  let at = calendar.date(bySettingHour: slot.hour, minute: 0, second: 0, of: day) else { return nil }
            return at > now && at <= expiry.addingTimeInterval(-3600) ? at : nil
        }
    }

    /// The Settings row turns into a warning from this long before the end.
    public static let warnBefore: TimeInterval = 2 * 86_400

    public static func isSoon(expiry: Date, now: Date) -> Bool { expiry.timeIntervalSince(now) <= warnBefore }

    /// - Parameters:
    ///   - endsText: the end date as the phone writes it, e.g. "Fri, Jan 2, 12:58 AM".
    ///   - bundleID: the installed app's own bundle ID: installing with it keeps the data.
    public static func message(endsText: String, bundleID: String?) -> (title: String, body: String) {
        let keep = bundleID.map { ", bundle ID \($0)," } ?? ""
        return ("Reinstall Pulse by \(endsText)",
                "Free signing runs out then and Pulse won't open. Install Pulse.ipa again with Sideloadly\(keep) and all your data stays.")
    }
}
