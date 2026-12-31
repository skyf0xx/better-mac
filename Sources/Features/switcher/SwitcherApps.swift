import AppKit
import DeskCore
import DeskRuntime

/// The saved list of apps the switcher leaves out.
@MainActor
final class SwitcherApps {
    private static let key = "switcher-exclusions"
    private let settings: SettingsStore
    private(set) var exclusions: SwitcherExclusions

    init(settings: SettingsStore) throws {
        self.settings = settings
        exclusions = try settings.load(SwitcherExclusions.self, for: Self.key) ?? SwitcherExclusions()
    }

    func setExcluded(_ excluded: Bool, _ bundleID: String) throws {
        var changed = exclusions
        changed.setExcluded(excluded, bundleID)
        try settings.save(changed, for: Self.key)
        exclusions = changed
    }

    func menuItem() -> NSMenuItem {
        AppChecklist.menuItem("Leave Out of ⌘Tab", ticked: exclusions.bundleIDs) { [weak self] in
            try self?.setExcluded($1, $0)
        }
    }
}
