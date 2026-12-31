import AppKit
import DeskRuntime
import DeskSystem

/// The file manager, modelled on Windows Explorer.
@MainActor
public final class ExplorerFeature: NSObject, Feature, NSMenuDelegate {
    public static let host = AppHost.explorer

    private let context: AppContext
    private var windows: ExplorerWindows?
    private var addressObserver: (any NSObjectProtocol)?
    private var defaultManager: DefaultManagerSwitch?
    private let settingsMenu = NSMenu(title: "Settings")

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let store = try ExplorerStore(settings: context.settings)
        let windows = ExplorerWindows(store: store)
        ExplorerMenu.menuBar(windows, store: store).forEach { NSApp.mainMenu?.addItem($0) }
        addSettingsMenu()
        self.windows = windows
        if !context.openRequests.hasWaiting { windows.openWindow(store.startLocation) }
        context.openRequests.handler = { [windows] in windows.open($0) }
        addressObserver = AddressRequest().observe { [windows] in windows.editAddress() }
        NSApp.activate()
        Places.askForAccess()
    }

    public func stop() {
        context.openRequests.handler = nil
        addressObserver.map(AddressRequest().stopObserving)
        addressObserver = nil
        windows = nil
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items = defaultManager.map { [$0.menuItem()] } ?? []
    }

    private func addSettingsMenu() {
        guard let bundleID = Bundle.main.bundleIdentifier, let appMenu = NSApp.mainMenu?.items.first?.submenu else { return }
        defaultManager = DefaultManagerSwitch(settings: context.settings, bundleID: bundleID)
        settingsMenu.delegate = self
        let item = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        item.submenu = settingsMenu
        appMenu.insertItem(item, at: 0)
        appMenu.insertItem(.separator(), at: 1)
    }
}
