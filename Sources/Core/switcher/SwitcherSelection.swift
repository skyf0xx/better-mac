/// The highlighted window while the switcher is open.
public struct SwitcherSelection: Equatable, Sendable {
    public enum Move: Equatable, Sendable {
        case next
        case previous
        case up
        case down
    }

    public private(set) var windows: [WindowID]
    public private(set) var index: Int

    /// Nil when there is nothing to switch to.
    ///
    /// - Parameter windows: most recently used first.
    public init?(windows: [WindowID], active: WindowID?, backwards: Bool) {
        guard !windows.isEmpty else { return nil }
        self.windows = windows
        // The first press goes to the previous window, not the one already in use.
        index = backwards ? windows.count - 1 : (windows[0] == active && windows.count > 1 ? 1 : 0)
    }

    public var selected: WindowID { windows[index] }

    /// Next and previous wrap around. Up and down stop at the first and last row.
    public mutating func move(_ move: Move, columns: Int) {
        switch move {
        case .next: index = (index + 1) % windows.count
        case .previous: index = (index + windows.count - 1) % windows.count
        case .up: if index >= columns { index -= columns }
        case .down:
            let isLastRow = index / columns == (windows.count - 1) / columns
            if !isLastRow { index = min(index + columns, windows.count - 1) }
        }
    }

    public mutating func select(_ id: WindowID) {
        if let found = windows.firstIndex(of: id) { index = found }
    }

    /// Drops windows that closed. Returns false when none are left.
    public mutating func keepOnly(_ open: Set<WindowID>) -> Bool {
        let removedBefore = windows[..<index].count { !open.contains($0) }
        windows.removeAll { !open.contains($0) }
        index = max(0, min(index - removedBefore, windows.count - 1))
        return !windows.isEmpty
    }
}
