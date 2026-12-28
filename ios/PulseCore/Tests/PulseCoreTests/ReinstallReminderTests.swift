import Foundation
import Testing
@testable import PulseCore

/// The reminder to install Pulse again before its free signing runs out (DESIGN.md §4b-15).

private var chicago: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Chicago")!
    return calendar
}

private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    chicago.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// The shape of an `embedded.mobileprovision`: signature bytes around a readable XML plist.
private func profile(expiration: String) -> Data {
    var data = Data([0x30, 0x82, 0x4E, 0x1F, 0x06, 0x09, 0x2A, 0x86, 0x48])
    data += Data("""
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
        <key>AppIDName</key><string>Pulse</string>
        <key>CreationDate</key><date>2026-12-26T06:58:26Z</date>
        <key>ExpirationDate</key><date>\(expiration)</date>
        <key>TimeToLive</key><integer>7</integer>
    </dict>
    </plist>
    """.utf8)
    data += Data([0xA0, 0x82, 0x0B, 0x00, 0x00])
    return data
}

@Test func theEndDateIsReadFromTheSigningProfile() {
    // Installed 2026-12-26 at 12:58 AM in Chicago time: signed for 7 days.
    #expect(ReinstallReminder.expiration(profile: profile(expiration: "2027-01-02T06:58:26Z"))
            == Date(timeIntervalSince1970: 1_798_873_106))
    #expect(ReinstallReminder.expiration(profile: Data("not a profile".utf8)) == nil)
    #expect(ReinstallReminder.expiration(profile: Data()) == nil)
}

@Test func itRemindsTwoDaysAndOneDayBefore() {
    let expiry = at(2027, 1, 2, 0, 58)
    #expect(ReinstallReminder.reminderDates(expiry: expiry, now: at(2026, 12, 27, 22, 30), calendar: chicago)
            == [at(2026, 12, 31, 10), at(2027, 1, 1, 10), at(2027, 1, 1, 19)])
    // Only the ones still ahead.
    #expect(ReinstallReminder.reminderDates(expiry: expiry, now: at(2027, 1, 1, 12), calendar: chicago) == [at(2027, 1, 1, 19)])
    #expect(ReinstallReminder.reminderDates(expiry: expiry, now: at(2027, 1, 1, 20), calendar: chicago).isEmpty)
    // Already expired: nothing.
    #expect(ReinstallReminder.reminderDates(expiry: expiry, now: at(2027, 1, 3, 9), calendar: chicago).isEmpty)
}

@Test func theSettingsRowWarnsFromTwoDaysBefore() {
    let expiry = at(2027, 1, 2, 0, 58)
    #expect(!ReinstallReminder.isSoon(expiry: expiry, now: at(2026, 12, 27, 22)))
    #expect(ReinstallReminder.isSoon(expiry: expiry, now: at(2026, 12, 31, 1)))
}

@Test func theMessageSaysHowToKeepTheData() {
    let message = ReinstallReminder.message(endsText: "Fri, Jan 2, 12:58 AM", bundleID: "dev.pulseband.app")
    #expect(message.title == "Reinstall Pulse by Fri, Jan 2, 12:58 AM")
    #expect(message.body == "Free signing runs out then and Pulse won't open. Install Pulse.ipa again with Sideloadly, bundle ID dev.pulseband.app, and all your data stays.")
    #expect(ReinstallReminder.message(endsText: "Fri", bundleID: nil).body
            == "Free signing runs out then and Pulse won't open. Install Pulse.ipa again with Sideloadly and all your data stays.")
}
