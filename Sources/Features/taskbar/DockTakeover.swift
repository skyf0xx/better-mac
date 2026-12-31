import DeskCore
import DeskRuntime
import DeskSystem

/// Hides the macOS Dock and puts the user's own settings back.
@MainActor
final class DockTakeover {
    private static let key = "dock-backup"

    private let settings: SettingsStore
    private let read: @MainActor () -> DockSettings
    private let apply: @MainActor (DockSettings) -> Void
    private var original: DockSettings?

    init(
        settings: SettingsStore,
        read: @escaping @MainActor () -> DockSettings = DockControl.current,
        apply: @escaping @MainActor (DockSettings) -> Void = DockControl.apply
    ) {
        self.settings = settings
        self.read = read
        self.apply = apply
    }

    /// The backup is on disk before the Dock changes, so a crash cannot lose it.
    func hide() throws {
        let original = DockSettings.original(current: read(), backup: try settings.load(DockSettings.self, for: Self.key))
        try settings.save(original, for: Self.key)
        self.original = original
        apply(.hidden)
    }

    func restore() {
        guard let original else { return }
        apply(original)
        self.original = nil
        // A backup that cannot be deleted would only restore the same settings again.
        try? settings.remove(Self.key)
    }
}
