import Foundation
import Testing
@testable import PulseCore

/// A new install of Pulse pairing the owner's band must keep every unsynced day on it (BandDataStart).

private func calendar(_ zone: String) -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: zone)!
    return cal
}

@Test func aNewInstallKeepsEverythingFromTheOwnersFirstPairingDay() {
    // 2026-12-26 in Denver: a new install pairs. Its data starts on 17 Nov 2026, not on the day it pairs.
    let cal = calendar("America/Denver")
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 1, minute: 10))!
    let start = BandDataStart.forFirstPairing(at: now, calendar: cal)
    #expect(start == cal.date(from: DateComponents(year: 2026, month: 11, day: 17)))
}

@Test func theDataStartIsNeverLaterThanToday() {
    // A phone clock set before the owner's first pairing: today, never a day still to come.
    let cal = calendar("America/Chicago")
    let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 9))!
    #expect(BandDataStart.forFirstPairing(at: now, calendar: cal) == cal.startOfDay(for: now))
}

@Test func pairingANewInstallErasesNoneOfTheUnsyncedDays() {
    // The band holds the unsynced days from 15 Dec 2026 9:00 to 25 Dec 23:00 (a few records an hour here). Before
    // 2026-12-26 a new install dropped and acked them all as the previous owner's, which erased them from the band.
    let cal = calendar("America/Denver")
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 1, minute: 10))!
    let lastSync = UInt32(cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 9))!.timeIntervalSince1970)
    let unsynced = (0..<(10 * 24 + 15)).flatMap { hour in samples(3, start: lastSync + UInt32(hour) * 3_600) }

    let cutoff = UInt32(BandDataStart.forFirstPairing(at: now, calendar: cal).timeIntervalSince1970)
    var h = SyncHarness(band: SimulatedBand(samples: unsynced, batchSize: 100))
    h.sync = HistorySync(discardBefore: cutoff)
    h.run()
    #expect(h.failure == nil)
    #expect(h.sync.recordsCleared == 0)
    #expect(h.saved.map(\.timestamp) == unsynced.map(\.timestamp))

    // What the old rule (the start of the pairing day) did with the same band: every unsynced day dropped and acked.
    var old = SyncHarness(band: SimulatedBand(samples: unsynced, batchSize: 100))
    old.sync = HistorySync(discardBefore: UInt32(cal.startOfDay(for: now).timeIntervalSince1970))
    old.run()
    #expect(old.saved.isEmpty)
    #expect(old.sync.recordsCleared == unsynced.count)
}
