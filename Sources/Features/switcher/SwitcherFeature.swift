import AppKit
import DeskRuntime

/// A Command-Tab switcher for individual windows.
///
/// It takes Command-Tab in the event tap and leaves the system shortcut enabled, so the system switcher works again as
/// soon as this app stops, however it stops.
@MainActor
public final class SwitcherFeature: Feature {
    public static let host = AppHost.shell
    public static let requiredPermissions = [Permission.accessibility]

    private let context: AppContext
    private var apps: SwitcherApps?
    private var controller: SwitcherController?
    private var subscription: EventSubscription?

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let apps = try SwitcherApps(settings: context.settings)
        let controller = SwitcherController(apps: apps)
        subscription = try context.events.subscribe(to: [.keyDown, .flagsChanged]) { [controller] type, event in
            controller.handle(type, event)
        }
        controller.start()
        self.apps = apps
        self.controller = controller
    }

    public func stop() {
        if let subscription { context.events.unsubscribe(subscription) }
        subscription = nil
        controller?.stop()
        controller = nil
        apps = nil
    }

    public func menuItems() -> [NSMenuItem] {
        apps.map { [$0.menuItem()] } ?? []
    }
}
