import AppKit
import DeskRuntime

/// A submenu that ticks apps on and off.
@MainActor
enum AppChecklist {
    /// Lists open apps, plus ticked apps that are not open.
    static func menuItem(
        _ title: String, ticked: Set<String>, leavingOut hidden: Set<String> = [],
        set: @escaping @MainActor (_ bundleID: String, _ isTicked: Bool) throws -> Void
    ) -> NSMenuItem {
        let menu = NSMenu()
        for app in choices(ticked, hidden) {
            let isTicked = ticked.contains(app.bundleID)
            menu.addItem(ActionMenuItem(app.name, checked: isTicked) {
                do { try set(app.bundleID, !isTicked) } catch { NSAlert(error: error).runModal() }
            })
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func choices(_ ticked: Set<String>, _ hidden: Set<String>) -> [(name: String, bundleID: String)] {
        var names: [String: String] = [:]
        for bundleID in ticked {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            names[bundleID] = url?.deletingPathExtension().lastPathComponent ?? bundleID
        }
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier, !hidden.contains(bundleID) else { continue }
            names[bundleID] = app.localizedName ?? bundleID
        }
        return names.map { (name: $0.value, bundleID: $0.key) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
