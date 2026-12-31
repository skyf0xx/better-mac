import AppKit
import DeskFeatures
import DeskRuntime

@MainActor
final class ExplorerDelegate: NSObject, NSApplicationDelegate {
    private let context = AppContext(host: .explorer, events: EventTap(), settings: .standard())
    private var features: FeatureHost?

    /// macOS calls this before the launch finishes when a folder starts the app.
    func application(_ application: NSApplication, open urls: [URL]) {
        context.openRequests.receive(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let features = FeatureHost(features: allFeatures, context: context)
        self.features = features
        NSApp.mainMenu = makeMenu()
        features.startReady()
        for failure in features.failures { NSAlert(error: failure.error).runModal() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        features?.stopAll()
    }

    private func makeMenu() -> NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(ActionMenuItem("Quit Explorer", key: "q") { NSApp.terminate(nil) })
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        let menu = NSMenu()
        menu.addItem(appItem)
        return menu
    }
}
