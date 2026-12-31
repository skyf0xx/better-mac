/// The macOS Dock preferences that the taskbar changes. Nil means the preference was not set.
public struct DockSettings: Codable, Equatable, Sendable {
    public var autohide: Bool?
    public var autohideDelay: Double?
    public var tileSize: Double?

    public init(autohide: Bool?, autohideDelay: Double?, tileSize: Double? = nil) {
        self.autohide = autohide
        self.autohideDelay = autohideDelay
        self.tileSize = tileSize
    }

    /// The delay is long enough that the Dock never appears by itself. Mission Control shows it regardless, so it is also
    /// small enough for the taskbar to cover it.
    public static let hidden = DockSettings(autohide: true, autohideDelay: 100_000, tileSize: 16)

    /// The settings to restore on quit. A backup left by a crash wins, because `current` is then the taskbar's own change.
    public static func original(current: DockSettings, backup: DockSettings?) -> DockSettings {
        if var backup {
            // A size other than the taskbar's own is the user's.
            if current.tileSize != hidden.tileSize { backup.tileSize = current.tileSize }
            return backup
        }
        return current == hidden ? DockSettings(autohide: nil, autohideDelay: nil) : current
    }
}
