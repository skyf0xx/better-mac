import AppKit
import DeskRuntime

/// The file manager window.
@MainActor
public final class ExplorerFeature: NSObject, Feature, NSMenuDelegate {
    public static let host = AppHost.explorer

    private let context: AppContext
    private var windows: ExplorerWindows?
    private var menu: ExplorerMenu?
    private var defaultManager: DefaultManagerSwitch?
    private let settingsMenu = NSMenu(title: "Settings")

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let store = try ExplorerStore(settings: context.settings)
        let windows = ExplorerWindows(store: store)
        let menu = ExplorerMenu(windows: windows)
        menu.menus().forEach { NSApp.mainMenu?.addItem($0) }
        addSettingsMenu()
        self.windows = windows
        self.menu = menu
        if !context.openRequests.hasWaiting { windows.openWindow(store.startFolder) }
        context.openRequests.handler = { [windows] in windows.open($0) }
        NSApp.activate()
    }

    public func stop() {
        context.openRequests.handler = nil
        windows = nil
        menu = nil
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items = defaultManager.map { [$0.menuItem()] } ?? []
    }

    private func addSettingsMenu() {
        guard let bundleID = Bundle.main.bundleIdentifier, let appMenu = NSApp.mainMenu?.items.first?.submenu else { return }
        defaultManager = DefaultManagerSwitch(settings: context.settings, bundleID: bundleID, app: Bundle.main.bundleURL)
        settingsMenu.delegate = self
        let item = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        item.submenu = settingsMenu
        appMenu.insertItem(item, at: 0)
        appMenu.insertItem(.separator(), at: 1)
    }
}
