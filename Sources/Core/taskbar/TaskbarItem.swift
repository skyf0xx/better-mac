/// What one taskbar button stands for: an app, or one profile of a browser.
public struct TaskbarItemID: Hashable, Codable, Sendable {
    public let bundleID: String
    public let profile: String?

    public init(bundleID: String, profile: String? = nil) {
        self.bundleID = bundleID
        self.profile = profile
    }
}

public struct TaskbarWindow: Equatable, Sendable {
    public let id: WindowID
    public let item: TaskbarItemID
    public let title: String
    public let isMinimised: Bool

    public init(id: WindowID, item: TaskbarItemID, title: String, isMinimised: Bool) {
        self.id = id
        self.item = item
        self.title = title
        self.isMinimised = isMinimised
    }
}

public struct TaskbarItem: Equatable, Sendable, Identifiable {
    public let id: TaskbarItemID
    public let isPinned: Bool
    public let windows: [TaskbarWindow]
    public let activeWindow: WindowID?

    public var isActive: Bool { activeWindow != nil }

    public enum ClickAction: Equatable, Sendable {
        case launch
        case activate(WindowID)
        case minimise(WindowID)
        case restore(WindowID)
        case chooseWindow
    }

    public var clickAction: ClickAction {
        guard let window = windows.first else { return .launch }
        guard windows.count == 1 else { return .chooseWindow }
        if window.isMinimised { return .restore(window.id) }
        return window.id == activeWindow ? .minimise(window.id) : .activate(window.id)
    }
}
