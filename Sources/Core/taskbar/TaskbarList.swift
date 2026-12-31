/// The buttons on the taskbar, in one row that the user can rearrange. Pinned and other open apps share the order. The row
/// is a grid: a button can have empty places before it.
public struct TaskbarList: Sendable {
    public private(set) var items: [TaskbarItem] = []
    /// The pinned apps, in the order of the row.
    public var pins: [TaskbarItemID] { order.filter(pinned.contains) }

    /// The empty places before each button, in the order of `items`.
    public var gaps: [Int] { order.map { space[$0] ?? 0 } }

    /// The gaps to save with the pins. A pin takes in the gaps of the buttons that are gone after a restart.
    public var pinGaps: [TaskbarGap] {
        var carried = 0
        return order.compactMap { id in
            carried += space[id] ?? 0
            guard pinned.contains(id) else { return nil }
            defer { carried = 0 }
            return carried > 0 ? TaskbarGap(item: id, places: carried) : nil
        }
    }

    private var order: [TaskbarItemID]
    private var space: [TaskbarItemID: Int]
    private var pinned: Set<TaskbarItemID>
    private var windows: [TaskbarWindow] = []
    private var activeWindow: WindowID?

    public init(pins: [TaskbarItemID] = [], gaps: [TaskbarGap] = []) {
        // Explorer can unpin an app while the taskbar is not running, which leaves its gap saved.
        let kept = gaps.filter { pins.contains($0.item) }
        space = Dictionary(kept.map { ($0.item, $0.places) }, uniquingKeysWith: { first, _ in first })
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

    /// Moves a button to a place of the grid, counted from the left and from 0. It goes one place at a time: a neighbouring
    /// button changes places with it, and an empty place stays where the button was.
    public mutating func move(_ id: TaskbarItemID, to place: Int) {
        guard var index = order.firstIndex(of: id) else { return }
        var current = index + gaps.prefix(index + 1).reduce(0, +)
        let target = max(place, 0)
        while current < target {
            let next = index + 1 < order.count ? order[index + 1] : nil
            if let next, space[next] == nil {
                order.swapAt(index, index + 1)
                space[next] = space.removeValue(forKey: id)
                index += 1
            } else {
                setGap(of: id, (space[id] ?? 0) + 1)
                if let next { setGap(of: next, (space[next] ?? 0) - 1) }
            }
            current += 1
        }
        while current > target {
            if let gap = space[id] {
                setGap(of: id, gap - 1)
                if index + 1 < order.count { setGap(of: order[index + 1], (space[order[index + 1]] ?? 0) + 1) }
            } else {
                let previous = order[index - 1]
                order.swapAt(index - 1, index)
                space[id] = space.removeValue(forKey: previous)
                index -= 1
            }
            current -= 1
        }
        rebuild()
    }

    /// Takes the gaps as they are shown, which on a crowded bar are fewer.
    public mutating func setGaps(_ shown: [Int]) {
        for (id, gap) in zip(order, shown) { setGap(of: id, gap) }
    }

    private mutating func setGap(of id: TaskbarItemID, _ places: Int) {
        space[id] = places > 0 ? places : nil
    }

    private mutating func rebuild() {
        let groups = Dictionary(grouping: windows, by: \.item)
        // A button that goes gives up its place, and the gap before it moves to the button after it.
        var carried = 0
        order = order.filter { id in
            guard pinned.contains(id) || groups[id] != nil else {
                carried += space.removeValue(forKey: id) ?? 0
                return false
            }
            if carried > 0 { setGap(of: id, (space[id] ?? 0) + carried) }
            carried = 0
            return true
        }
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
