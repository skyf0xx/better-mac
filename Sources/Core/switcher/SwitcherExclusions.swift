/// Apps whose windows the switcher leaves out.
public struct SwitcherExclusions: Codable, Equatable, Sendable {
    public private(set) var bundleIDs: Set<String>

    public init(bundleIDs: Set<String> = []) {
        self.bundleIDs = bundleIDs
    }

    public func contains(_ bundleID: String) -> Bool { bundleIDs.contains(bundleID) }

    public mutating func setExcluded(_ excluded: Bool, _ bundleID: String) {
        if excluded { bundleIDs.insert(bundleID) } else { bundleIDs.remove(bundleID) }
    }
}
