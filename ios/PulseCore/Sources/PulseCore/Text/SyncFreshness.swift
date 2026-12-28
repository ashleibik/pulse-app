import Foundation

/// Today's "Last synced" line (DESIGN.md §4b): how long ago a pull from the band last finished, and a warning once that is
/// long enough to mean the background sync has stopped (docs/METRICS.md §15, "Keeping Pulse awake").
public enum SyncFreshness {
    /// Past this without a finished pull, the line becomes a warning. Pulls run every 5 minutes in the background.
    public static let staleAfter: TimeInterval = 2 * 3600

    public struct Line: Equatable, Sendable {
        public let text: String
        public let isStale: Bool
    }

    /// A pull shows its progress once it has run this long: shorter pulls are over before the line could be read.
    public static let progressAfter: TimeInterval = 5

    /// - Parameters:
    ///   - lastSync: when the newest pull finished (`BandRecord.lastHistorySyncAt`); nil = never, then there is no line
    ///     except the first pull's own progress.
    ///   - syncing: a pull is running right now.
    ///   - fraction: how much of the band's unsynced data this pull has saved (`BandSession.Progress.fraction`), if known.
    ///   - pullElapsed: how long this pull has run.
    public static func line(lastSync: Date?, now: Date, syncing: Bool,
                            fraction: Double? = nil, pullElapsed: TimeInterval? = nil) -> Line? {
        let progress = syncing ? progressText(fraction: fraction, elapsed: pullElapsed) : nil
        guard let lastSync else { return progress.map { Line(text: "Syncing… " + $0, isStale: false) } }
        let age = max(0, now.timeIntervalSince(lastSync))
        let stale = age >= staleAfter
        if syncing {
            if let progress {
                return Line(text: (stale ? "Syncing \(span(age)) · " : "Syncing… ") + progress, isStale: false)
            }
            return Line(text: stale ? "Syncing… last synced \(ago(age))" : "Syncing…", isStale: false)
        }
        if age < 60 { return Line(text: "Synced just now", isStale: false) }
        if age < 3600 { return Line(text: "Synced \(ago(age))", isStale: false) }
        return Line(text: "Last synced \(ago(age))", isStale: stale)
    }

    /// 240 s -> "4 min ago", 2h 14m -> "2h 14m ago", 3 days -> "3 days ago".
    static func ago(_ age: TimeInterval) -> String { span(age) + " ago" }

    /// 240 s -> "4 min", 2h 14m -> "2h 14m", 3 days -> "3 days".
    static func span(_ age: TimeInterval) -> String {
        let minutes = Int(age / 60)
        if minutes < 60 { return "\(max(1, minutes)) min" }
        if minutes < 24 * 60 { return PulseFormat.duration(minutes: minutes) }
        let days = minutes / (24 * 60)
        return days == 1 ? "1 day" : "\(days) days"
    }

    /// "48% · about 3 min left": the share saved, and the time left at the pace so far. nil while the pull is too young
    /// or too little is done for the pace to mean anything.
    static func progressText(fraction: Double?, elapsed: TimeInterval?) -> String? {
        guard let fraction, let elapsed, elapsed >= progressAfter, fraction >= 0.01, fraction < 1 else { return nil }
        let left = elapsed * (1 - fraction) / fraction
        let minutes = Int((left / 60).rounded(.up))
        let time = left < 60 ? "under a minute left"
            : minutes < 60 ? "about \(minutes) min left"
            : "about \(PulseFormat.duration(minutes: minutes)) left"
        return "\(Int((fraction * 100).rounded(.down)))% · " + time
    }
}
