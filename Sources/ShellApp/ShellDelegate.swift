import AppKit
import DeskFeatures
import DeskRuntime
import ServiceManagement

@MainActor
final class ShellDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var features: FeatureHost?
    private var statusItem: NSStatusItem?
    private var permissionTimer: Timer?
    private var signals: TerminationSignals?

    func applicationDidFinishLaunching(_ notification: Notification) {
        signals = TerminationSignals()
        let context = AppContext(host: .shell, events: EventTap(), settings: .standard())
        let features = FeatureHost(features: allFeatures, context: context)
        self.features = features

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Mac Desktop")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        features.startReady()
        if features.missingPermissions.contains(.accessibility) { Permission.accessibility.request() }
        if !features.missingPermissions.isEmpty { waitForPermissions() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        features?.stopAll()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let features else { return }
        menu.removeAllItems()
        for failure in features.failures {
            let item = NSMenuItem(title: "\(failure.feature) could not start", action: nil, keyEquivalent: "")
            item.toolTip = String(describing: failure.error)
            menu.addItem(item)
        }
        for permission in features.missingPermissions {
            menu.addItem(ActionMenuItem("Allow \(permission.title)…") {
                permission.request()
                permission.openSettings()
            })
        }
        let items = features.menuItems
        if !menu.items.isEmpty && !items.isEmpty { menu.addItem(.separator()) }
        items.forEach(menu.addItem)
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        menu.addItem(ActionMenuItem("Start at Login", checked: SMAppService.mainApp.status == .enabled) { [weak self] in
            self?.toggleLoginItem()
        })
        menu.addItem(ActionMenuItem("Quit", key: "q") { NSApp.terminate(nil) })
    }

    private func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    /// macOS sends no notification when a permission is granted.
    private func waitForPermissions() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let features = self?.features else { return }
                features.startReady()
                if features.missingPermissions.isEmpty { self?.permissionTimer?.invalidate() }
            }
        }
    }
}
