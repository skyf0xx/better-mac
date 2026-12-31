import AppKit
import DeskFeatures
import DeskRuntime

@MainActor
final class ShellDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var context: AppContext?
    private var features: FeatureHost?
    private var statusItem: NSStatusItem?
    private var permissionTimer: Timer?
    private var signals: TerminationSignals?

    func applicationDidFinishLaunching(_ notification: Notification) {
        signals = TerminationSignals()
        let context = AppContext(host: .shell, events: EventTap(), settings: .standard())
        if InstallOffer.takesOver(settings: context.settings) { return }
        let features = FeatureHost(features: allFeatures, context: context)
        self.features = features

        context.appMenu = { [weak self] in self?.appMenu() ?? [] }
        self.context = context

        startReady()
        if !features.missingPermissions.isEmpty { waitForPermissions() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        features?.stopAll()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        context?.onReopen()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) { menu.items = appMenu() }

    private func startReady() {
        features?.startReady()
        showStatusItem(context?.isAppMenuOffered != true)
    }

    /// The taskbar offers the menu. The icon stands in for it while the taskbar cannot run.
    private func showStatusItem(_ isShown: Bool) {
        guard isShown != (statusItem != nil) else { return }
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Better Mac")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    private func appMenu() -> [NSMenuItem] {
        guard let features else { return [] }
        let failures = features.failures.map { failure in
            let item = NSMenuItem(title: "\(failure.feature) could not start", action: nil, keyEquivalent: "")
            item.toolTip = String(describing: failure.error)
            return item
        }
        let quit = ActionMenuItem("Quit Better Mac") { NSApp.terminate(nil) }
        return Array([failures, features.menuItems, [quit]].filter { !$0.isEmpty }.joined(separator: [.separator()]))
    }

    /// macOS sends no notification when a permission is granted.
    private func waitForPermissions() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let delegate = self else { return }
                delegate.startReady()
                if delegate.features?.missingPermissions.isEmpty == true { delegate.permissionTimer?.invalidate() }
            }
        }
    }
}
