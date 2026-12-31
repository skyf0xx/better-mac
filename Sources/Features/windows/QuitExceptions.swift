import AppKit
import DeskCore
import DeskRuntime

/// The saved list of apps the red button never quits.
@MainActor
public final class QuitExceptions {
    /// The running list, for other features that offer the same choice.
    public internal(set) static weak var active: QuitExceptions?

    private static let key = "quit-exceptions"
    private let settings: SettingsStore
    public private(set) var rule: QuitRule

    public init(settings: SettingsStore) throws {
        self.settings = settings
        rule = try settings.load(QuitRule.self, for: Self.key) ?? QuitRule()
    }

    public func setKeepsRunning(_ keeps: Bool, for bundleID: String) throws {
        var changed = rule
        changed.setKeepsRunning(keeps, for: bundleID)
        try settings.save(changed, for: Self.key)
        rule = changed
    }

    func menuItem() -> NSMenuItem {
        let menu = NSMenu()
        for app in choices() {
            let keeps = rule.keepsRunning(app.bundleID)
            let item = ActionMenuItem(app.name, checked: keeps) { [weak self] in
                do { try self?.setKeepsRunning(!keeps, for: app.bundleID) } catch { NSAlert(error: error).runModal() }
            }
            menu.addItem(item)
        }
        let item = NSMenuItem(title: "Keep Running When Closed", action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    /// Open apps, plus exceptions that are not open.
    private func choices() -> [(name: String, bundleID: String)] {
        var names: [String: String] = [:]
        for bundleID in rule.exceptions {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            names[bundleID] = url?.deletingPathExtension().lastPathComponent ?? bundleID
        }
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier, bundleID != QuitRule.finder else { continue }
            names[bundleID] = app.localizedName ?? bundleID
        }
        return names.map { (name: $0.value, bundleID: $0.key) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
