import Foundation

/// How far a copy has come, and how long it still needs.
public struct TransferProgress: Equatable, Sendable {
    /// The first moments say little about the speed.
    private static let settling: TimeInterval = 2

    public var done: Int64
    public var total: Int64
    public var elapsed: TimeInterval

    public init(done: Int64 = 0, total: Int64 = 0, elapsed: TimeInterval = 0) {
        self.done = done
        self.total = total
        self.elapsed = elapsed
    }

    public var share: Double { total > 0 ? min(1, max(0, Double(done) / Double(total))) : 0 }

    public var remaining: TimeInterval? {
        guard elapsed >= Self.settling, done > 0, total > done else { return nil }
        return elapsed / Double(done) * Double(total - done)
    }

    public var remainingText: String {
        guard let remaining else { return "Calculating…" }
        let seconds = Int(remaining.rounded(.up))
        if seconds < 60 { return "About \(max(5, (seconds + 4) / 5 * 5)) seconds" }
        let minutes = (seconds + 59) / 60
        if minutes < 60 { return minutes == 1 ? "About 1 minute" : "About \(minutes) minutes" }
        let hours = (minutes + 59) / 60
        return hours == 1 ? "About 1 hour" : "About \(hours) hours"
    }
}
