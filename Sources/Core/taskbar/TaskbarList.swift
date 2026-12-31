/// The buttons on the taskbar: pins in their own order, then other open apps in the order they appeared.
public struct TaskbarList: Sendable {
    public private(set) var pins: [TaskbarItemID]
    public private(set) var items: [TaskbarItem] = []

    private var windows: [TaskbarWindow] = []
    private var activeWindow: WindowID?
    private var openOrder: [TaskbarItemID] = []

    public init(pins: [TaskbarItemID] = []) {
        self.pins = pins
        rebuild()
    }

    public mutating func update(windows: [TaskbarWindow], activeWindow: WindowID?) {
        self.windows = windows
        self.activeWindow = activeWindow
        rebuild()
    }

    /// A newly pinned app joins the end of the pins.
    public mutating func pin(_ id: TaskbarItemID) {
        guard !pins.contains(id) else { return }
        pins.append(id)
        rebuild()
    }

    public mutating func unpin(_ id: TaskbarItemID) {
        pins.removeAll { $0 == id }
        rebuild()
    }

    private mutating func rebuild() {
        let groups = Dictionary(grouping: windows, by: \.item)
        openOrder.removeAll { groups[$0] == nil }
        for window in windows where !openOrder.contains(window.item) { openOrder.append(window.item) }
        items = (pins + openOrder.filter { !pins.contains($0) }).map { id in
            let own = (groups[id] ?? []).sorted { $0.id.number < $1.id.number }
            return TaskbarItem(
                id: id, isPinned: pins.contains(id), windows: own,
                activeWindow: own.first { $0.id == activeWindow }?.id
            )
        }
    }
}
