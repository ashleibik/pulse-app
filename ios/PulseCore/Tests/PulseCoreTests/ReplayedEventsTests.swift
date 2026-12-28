import Foundation
import Testing
@testable import PulseCore

/// During a download the band replays the events it stored with its history: on 2026-12-27 the sync log showed
/// "BATTERY 53.2%" dated that morning arriving after a fresh GET_BATTERY_LEVEL of 37.9%, and the app showed 46%
/// (the last replayed one). Old events go to the sync log only; the band's state comes from recent ones.

private func le16(_ v: UInt16) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8)] }
private func le32(_ v: UInt32) -> [UInt8] { (0..<4).map { UInt8((v >> (8 * UInt32($0))) & 0xFF) } }

private func eventFrame(_ id: Whoop.EventID, at time: UInt32, body: [UInt8] = []) -> [UInt8] {
    let inner: [UInt8] = [Whoop.PacketType.event.rawValue, 0] + le16(id.rawValue) + le32(time) + [0, 0]
        + le16(UInt16(body.count)) + body
    return Whoop.buildFrame(inner: inner)
}

private func batteryBody(_ percent: Double, charging: Bool = false) -> [UInt8] {
    [0] + le32(UInt32((percent * 10).rounded())) + le32(3900) + [charging ? 1 : 0]
}

/// A session that said hello and downloaded 250 s of history; the band's battery read 76.5%.
private func syncedSession() -> (h: SessionHarness, now: Double) {
    let start: UInt32 = 1_750_000_000
    var h = SessionHarness(band: SimulatedBand(samples: samples(250, start: start), batchSize: 100, mtuPayload: 20,
                                               clock: start + 250), now: Double(start) + 251)
    h.run()
    #expect(h.session.info.batteryPercent == 76.5)
    return (h, h.now)
}

private func send(_ h: inout SessionHarness, _ frame: [UInt8], on uuid: String = Whoop.dataUUID, at now: Double) -> [String] {
    h.session.receive(characteristic: uuid.uppercased(), bytes: frame, now: now)
        .compactMap { if case .trace(let line) = $0 { line } else { nil } }
}

@Test func aBatteryLevelReplayedWithTheHistoryIsNotTheBatteryNow() {
    var (h, now) = syncedSession()
    let thisMorning = UInt32(now) - 5 * 3600
    let trace = send(&h, eventFrame(.batteryLevel, at: thisMorning, body: batteryBody(53.2, charging: true)), at: now)
    #expect(h.session.info.batteryPercent == 76.5)
    #expect(h.session.info.isCharging != true)
    #expect(trace.contains { $0.contains("BATTERY 53.2%") && $0.contains("old: not the band's state now") })
}

@Test func aLiveBatteryLevelIsTheBatteryNow() {
    var (h, now) = syncedSession()
    let trace = send(&h, eventFrame(.batteryLevel, at: UInt32(now) + 20, body: batteryBody(37.9)), on: Whoop.eventsUUID, at: now + 20)
    #expect(h.session.info.batteryPercent == 37.9)
    #expect(h.session.info.isCharging == false)
    #expect(!trace.contains { $0.contains("old:") })
}

@Test func aRecentReplayedReadingOlderThanTheFreshOneDoesNotReplaceIt() {
    var (h, now) = syncedSession()
    // Within the last 10 minutes, but 5 minutes before GET_BATTERY_LEVEL answered.
    _ = send(&h, eventFrame(.batteryLevel, at: UInt32(now) - 300, body: batteryBody(41.0)), at: now)
    #expect(h.session.info.batteryPercent == 76.5)
}

@Test func eventsNeverStepBackToAnOlderState() {
    var (h, now) = syncedSession()
    _ = send(&h, eventFrame(.wristOn, at: UInt32(now) + 30), on: Whoop.eventsUUID, at: now + 30)
    #expect(h.session.info.isWorn == true)
    _ = send(&h, eventFrame(.wristOff, at: UInt32(now) + 10), at: now + 31)        // older, arrived late
    #expect(h.session.info.isWorn == true)
    _ = send(&h, eventFrame(.wristOff, at: UInt32(now) + 60), on: Whoop.eventsUUID, at: now + 60)
    #expect(h.session.info.isWorn == false)
}

@Test func aWristOffOrChargerFromHoursAgoChangesNothing() {
    var (h, now) = syncedSession()
    _ = send(&h, eventFrame(.wristOn, at: UInt32(now)), on: Whoop.eventsUUID, at: now)
    let yesterday = UInt32(now) - 20 * 3600
    _ = send(&h, eventFrame(.wristOff, at: yesterday), at: now)
    _ = send(&h, eventFrame(.chargingOn, at: yesterday + 60), at: now)
    #expect(h.session.info.isWorn == true)
    #expect(h.session.info.isCharging != true)
}

@Test func anEventDatedByAnUnsetClockIsNotTheBandsState() {
    var (h, now) = syncedSession()
    _ = send(&h, eventFrame(.batteryLevel, at: 4242, body: batteryBody(12.0)), at: now)
    #expect(h.session.info.batteryPercent == 76.5)
}
