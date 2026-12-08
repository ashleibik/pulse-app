import Foundation
import Testing
@testable import PulseCore

/// The low-battery pause (docs/METRICS.md §15, "Low battery"): when downloads stop, how Pulse tells the band is charging when
/// the band doesn't say so, and the battery-only check that replaces a pull while paused.

/// Feeds the readings in order; for each, whether the band then looks like it is charging.
private func charging(_ readings: [Double], lastReading: Double? = nil) -> [Bool] {
    var guess = ChargingGuess(lastReading: lastReading)
    return readings.map { guess.add($0) }
}

@Test func downloadsPauseBelowFivePercentUnlessCharging() {
    #expect(LowBatteryPause.isLow(4.9, charging: nil))
    #expect(LowBatteryPause.isLow(4.9, charging: false))
    #expect(!LowBatteryPause.isLow(4.9, charging: true))
    #expect(!LowBatteryPause.isLow(5.0, charging: nil))
    #expect(!LowBatteryPause.isLow(nil, charging: false))       // no reading: never paused on a guess
}

@Test func aNearlyFlatBandOnTheChargerIsSeenCharging() {
    // 2026-12-06: the band went under 5% and was charged. GET_BATTERY_LEVEL has no charging flag, so a band at 4.2% on the
    // charger looked like one that wasn't. Read again every few minutes on the kept connection, it rises.
    // 4.2: lower than the stored 4.6 (it ran down, or ran flat and restarted). 4.8: up 0.6% from the lowest, not yet.
    // 5.3: up 1.1%, charging. 8.6: a small dip on the charger, still charging.
    #expect(charging([4.2, 4.8, 5.3, 9.0, 8.6], lastReading: 4.6) == [false, false, true, true, true])
}

@Test func aBandTakenOffTheChargerStopsLookingCharged() {
    // Until 2026-12-08 one rise counted as charging for the rest of the connection, and the connection now lasts days.
    // 61.4: under 1% below the highest (62). 60.9: 1.1% below it, off the charger. 61.6: 1.1% above the lowest, back on.
    #expect(charging([40, 62, 61.4, 60.9, 60.5, 61.6], lastReading: 3.0) == [true, true, true, false, false, true])
}

@Test func aSlowlyEmptyingBandNeverLooksCharged() {
    // Readings every 5 minutes on a band losing about 1% an hour, with the small ups and downs of the reading.
    let readings = [5.9, 6.0, 5.8, 5.9, 5.7, 5.8, 5.6, 5.5, 5.6, 5.3, 5.4, 5.1, 5.2, 4.9, 5.0, 4.8]
    #expect(charging(readings, lastReading: 6.0) == readings.map { _ in false })
}

@Test func theFirstReadingWithoutAStoredOneIsNotCharging() {
    #expect(charging([3.5, 4.5]) == [false, true])
}

@Test func whilePausedPulseReadsOnlyTheBattery() {
    let start: UInt32 = 1_750_000_000
    var h = SessionHarness(band: SimulatedBand(samples: samples(150, start: start), batchSize: 100, mtuPayload: 20,
                                               clock: start + 150), now: Double(start) + 151)
    // Before the first download has finished there is nothing to ask in between.
    let tooEarly = h.session.askBattery()
    #expect(tooEarly.isEmpty)
    h.run()
    #expect(h.finishedRecords == 150)

    // The band recorded more, and its battery is low: the check reads the battery and downloads nothing.
    h.band.record(samples(60, start: start + 150))
    h.band.batteryDeciPercent = 42
    h.writes = []
    h.finishedRecords = nil
    h.lastInfo = nil
    h.run(effects: h.session.askBattery())
    #expect(h.writes == ["GET_BATTERY_LEVEL"])
    #expect(h.lastInfo?.batteryPercent == 4.2)
    #expect(h.finishedRecords == nil)
    #expect(h.saved.count == 150)
    #expect(h.session.phase == .finished)

    // Charged: the next pull downloads what the band kept.
    h.band.batteryDeciPercent = 61
    h.run(effects: h.session.pullAgain())
    #expect(h.finishedRecords == 60)
    #expect(h.lastInfo?.batteryPercent == 6.1)
    #expect(h.saved.map(\.timestamp) == (0..<210).map { start + UInt32($0) })

    // During a download the check sends nothing: it would mix into the download's conversation.
    _ = h.session.pullAgain()
    #expect(h.session.phase == .syncing)
    let duringDownload = h.session.askBattery()
    #expect(duringDownload.isEmpty)
}
