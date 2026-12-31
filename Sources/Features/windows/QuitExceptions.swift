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
        AppChecklist.menuItem(
            "Don’t Quit with Red Button", ticked: rule.exceptions, leavingOut: [QuitRule.finder]
        ) { [weak self] in try self?.setKeepsRunning($1, for: $0) }
    }
}
