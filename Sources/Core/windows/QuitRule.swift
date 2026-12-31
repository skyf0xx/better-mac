/// Decides whether closing a window also quits its app.
public struct QuitRule: Codable, Equatable, Sendable {
    public static let finder = "com.apple.finder"

    /// Bundle identifiers of apps that keep running.
    public private(set) var exceptions: Set<String>

    public init(exceptions: Set<String> = []) {
        self.exceptions = exceptions
    }

    public func keepsRunning(_ bundleID: String) -> Bool {
        bundleID == Self.finder || exceptions.contains(bundleID)
    }

    public func shouldQuit(_ bundleID: String, remainingWindows: Int) -> Bool {
        remainingWindows == 0 && !keepsRunning(bundleID)
    }

    /// Finder is always an exception, so it cannot be changed.
    public mutating func setKeepsRunning(_ keeps: Bool, for bundleID: String) {
        guard bundleID != Self.finder else { return }
        if keeps { exceptions.insert(bundleID) } else { exceptions.remove(bundleID) }
    }
}
