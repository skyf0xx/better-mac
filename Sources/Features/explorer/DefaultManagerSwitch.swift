import AppKit
import DeskRuntime
import DeskSystem

/// Makes Explorer the app that "Show in Finder" opens, and puts the earlier choice back.
@MainActor
final class DefaultManagerSwitch {
    private static let key = "explorer-previous-file-manager"
    private let settings: SettingsStore
    private let bundleID: String
    private let read: @MainActor () -> DefaultFileManager.Setting
    private let apply: @MainActor (DefaultFileManager.Setting) -> Void
    private let isInstalled: @MainActor (String) -> Bool

    init(
        settings: SettingsStore, bundleID: String,
        read: @escaping @MainActor () -> DefaultFileManager.Setting = DefaultFileManager.current,
        apply: @escaping @MainActor (DefaultFileManager.Setting) -> Void = DefaultFileManager.apply,
        isInstalled: @escaping @MainActor (String) -> Bool = DefaultFileManager.isInstalled
    ) {
        self.settings = settings
        self.bundleID = bundleID
        self.read = read
        self.apply = apply
        self.isInstalled = isInstalled
    }

    var isOn: Bool { read().viewer == bundleID }

    /// The earlier choice is saved first, so it is never lost. Finder stands in for an earlier app that is gone.
    func setOn(_ on: Bool) throws {
        guard on != isOn else { return }
        if on {
            try settings.save(read(), for: Self.key)
            apply(DefaultFileManager.Setting(viewer: bundleID))
        } else {
            let earlier = try settings.load(DefaultFileManager.Setting.self, for: Self.key)?.viewer
            apply(DefaultFileManager.Setting(viewer: earlier.flatMap { isInstalled($0) ? $0 : nil }))
            try settings.remove(Self.key)
        }
    }

    func menuItem() -> NSMenuItem {
        let isOn = isOn
        return ActionMenuItem("Use Explorer for “Show in Finder”", checked: isOn) { [self] in
            do { try setOn(!isOn) } catch { NSAlert(error: error).runModal() }
        }
    }
}
