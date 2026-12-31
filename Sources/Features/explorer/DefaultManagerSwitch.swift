import AppKit
import DeskRuntime
import DeskSystem

/// Makes Explorer the app that opens folders, and puts the earlier choice back.
@MainActor
final class DefaultManagerSwitch {
    private static let key = "explorer-previous-file-manager"
    private let settings: SettingsStore
    private let bundleID: String
    private let app: URL
    private let read: @MainActor () -> DefaultFileManager.Setting
    private let apply: @MainActor (DefaultFileManager.Setting) async throws -> Void

    init(
        settings: SettingsStore, bundleID: String, app: URL,
        read: @escaping @MainActor () -> DefaultFileManager.Setting = DefaultFileManager.current,
        apply: @escaping @MainActor (DefaultFileManager.Setting) async throws -> Void = DefaultFileManager.apply
    ) {
        self.settings = settings
        self.bundleID = bundleID
        self.app = app
        self.read = read
        self.apply = apply
    }

    var isOn: Bool { read().viewer == bundleID }

    /// The earlier choice is saved first, so it is never lost.
    func setOn(_ on: Bool) async throws {
        guard on != isOn else { return }
        if on {
            try settings.save(read(), for: Self.key)
            try await apply(DefaultFileManager.Setting(viewer: bundleID, folderApp: app))
        } else {
            let finder = DefaultFileManager.Setting(viewer: nil, folderApp: URL(filePath: "/System/Library/CoreServices/Finder.app"))
            try await apply(try settings.load(DefaultFileManager.Setting.self, for: Self.key) ?? finder)
            try settings.remove(Self.key)
        }
    }

    func menuItem() -> NSMenuItem {
        let isOn = isOn
        return ActionMenuItem("Open Folders from Other Apps", checked: isOn) { [self] in
            Task {
                do { try await setOn(!isOn) } catch { NSAlert(error: error).runModal() }
            }
        }
    }
}
