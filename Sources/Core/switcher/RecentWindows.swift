/// Windows in the order they were last used.
public struct RecentWindows: Sendable {
    private var order: [WindowID]

    /// - Parameter frontToBack: the windows on screen now, which stands in for use before launch.
    public init(frontToBack: [WindowID] = []) {
        order = frontToBack
    }

    public mutating func used(_ id: WindowID) {
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
    }

    /// Windows that were never used keep their given order, after the others. Closed windows are forgotten.
    public mutating func sorted(_ open: [WindowID]) -> [WindowID] {
        let present = Set(open)
        order.removeAll { !present.contains($0) }
        let known = Set(order)
        return order + open.filter { !known.contains($0) }
    }
}
