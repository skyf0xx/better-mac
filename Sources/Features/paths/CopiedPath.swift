import DeskRuntime

/// The last path copied in Explorer, saved so that the taskbar's process can read it.
@MainActor
struct CopiedPath {
    private static let key = "copied-path"
    let settings: SettingsStore

    /// Empty when no path was copied yet.
    var value: String { (try? settings.load(String.self, for: Self.key)) ?? "" }

    func save(_ path: String) throws { try settings.save(path, for: Self.key) }
}
