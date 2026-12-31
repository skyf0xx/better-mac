import AppKit

public enum AppHost: Sendable {
    case shell
    case explorer
}

/// The parts of the app's menu, from top to bottom.
public enum MenuGroup: CaseIterable, Sendable {
    /// How the app acts on windows and apps.
    case behaviour
    /// Starting the app and what it is allowed to do.
    case setup
    /// What the app is and which version.
    case about
    /// Taking the app off the Mac.
    case removal
}

/// One module's entry point. An app creates every feature whose `host` matches it.
@MainActor
public protocol Feature: AnyObject {
    static var host: AppHost { get }
    static var requiredPermissions: [Permission] { get }
    static var menuGroup: MenuGroup { get }

    init(context: AppContext)

    /// Called once, after every required permission is granted.
    func start() throws
    /// Undoes every system-wide change. Called before the app quits.
    func stop()
    /// Items shown in the app's menu while the feature runs.
    func menuItems() -> [NSMenuItem]
    /// The items for one part of the menu. A feature with items in several parts says which go where.
    func menuItems(in group: MenuGroup) -> [NSMenuItem]
}

extension Feature {
    public static var requiredPermissions: [Permission] { [] }
    public static var menuGroup: MenuGroup { .behaviour }
    public func menuItems() -> [NSMenuItem] { [] }
    public func menuItems(in group: MenuGroup) -> [NSMenuItem] { group == Self.menuGroup ? menuItems() : [] }
}

/// Services shared by every feature in one app.
@MainActor
public final class AppContext {
    public let host: AppHost
    public let events: EventTap
    public let settings: SettingsStore
    public let openRequests = OpenRequests()
    /// The items of the app's menu, for the feature that shows it.
    public var appMenu: () -> [NSMenuItem] = { [] }
    /// A feature offers the app's menu now, so it needs no icon in the menu bar.
    public var isAppMenuOffered = false
    /// The user opened the app while it was already running.
    public var onReopen: () -> Void = {}

    public init(host: AppHost, events: EventTap, settings: SettingsStore) {
        self.host = host
        self.events = events
        self.settings = settings
    }
}
