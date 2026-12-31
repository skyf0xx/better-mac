/// The buttons on the taskbar, in one row that the user can rearrange. Pinned and other open apps share the order.
public struct TaskbarList: Sendable {
    public private(set) var items: [TaskbarItem] = []
    /// The pinned apps, in the order of the row.
    public var pins: [TaskbarItemID] { order.filter(pinned.contains) }

    private var order: [TaskbarItemID]
    private var pinned: Set<TaskbarItemID>
    private var windows: [TaskbarWindow] = []
    private var activeWindow: WindowID?

    public init(pins: [TaskbarItemID] = []) {
        order = pins
        pinned = Set(pins)
        rebuild()
    }

    /// Newly opened apps join the end of the row.
    public mutating func update(windows: [TaskbarWindow], activeWindow: WindowID?) {
        self.windows = windows
        self.activeWindow = activeWindow
        rebuild()
    }

    /// An open app keeps its place. Any other joins the end of the row.
    public mutating func pin(_ id: TaskbarItemID) {
        pinned.insert(id)
        if !order.contains(id) { order.append(id) }
        rebuild()
    }

    public mutating func unpin(_ id: TaskbarItemID) {
        pinned.remove(id)
        rebuild()
    }

    /// Takes over pins that another process saved. Buttons already in the row keep their places.
    public mutating func followPins(_ saved: [TaskbarItemID]) {
        pinned = Set(saved)
        order += saved.filter { !order.contains($0) }
        rebuild()
    }

    /// Moves a button so that it ends up at `index`.
    public mutating func move(_ id: TaskbarItemID, to index: Int) {
        guard let current = order.firstIndex(of: id) else { return }
        order.remove(at: current)
        order.insert(id, at: min(max(index, 0), order.count))
        rebuild()
    }

    private mutating func rebuild() {
        let groups = Dictionary(grouping: windows, by: \.item)
        order.removeAll { !pinned.contains($0) && groups[$0] == nil }
        for window in windows where !order.contains(window.item) { order.append(window.item) }
        items = order.map { id in
            let own = (groups[id] ?? []).sorted { $0.id.number < $1.id.number }
            return TaskbarItem(
                id: id, isPinned: pinned.contains(id), windows: own,
                activeWindow: own.first { $0.id == activeWindow }?.id
            )
        }
    }
}
