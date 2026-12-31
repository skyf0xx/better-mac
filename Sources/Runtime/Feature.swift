import AppKit

public enum AppHost: Sendable {
    case shell
    case explorer
}

/// One module's entry point. An app creates every feature whose `host` matches it.
@MainActor
public protocol Feature: AnyObject {
    static var host: AppHost { get }
    static var requiredPermissions: [Permission] { get }

    init(context: AppContext)

    /// Called once, after every required permission is granted.
    func start() throws
    /// Undoes every system-wide change. Called before the app quits.
    func stop()
    /// Items shown in the menu bar menu while the feature runs.
    func menuItems() -> [NSMenuItem]
}

extension Feature {
    public static var requiredPermissions: [Permission] { [] }
    public func menuItems() -> [NSMenuItem] { [] }
}

/// Services shared by every feature in one app.
@MainActor
public final class AppContext {
    public let host: AppHost
    public let events: EventTap
    public let settings: SettingsStore
    public let openRequests = OpenRequests()

    public init(host: AppHost, events: EventTap, settings: SettingsStore) {
        self.host = host
        self.events = events
        self.settings = settings
    }
}
