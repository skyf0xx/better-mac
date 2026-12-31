/// The macOS Dock preferences that the taskbar changes. Nil means the preference was not set.
public struct DockSettings: Codable, Equatable, Sendable {
    public var autohide: Bool?
    public var autohideDelay: Double?

    public init(autohide: Bool?, autohideDelay: Double?) {
        self.autohide = autohide
        self.autohideDelay = autohideDelay
    }

    /// Long enough that the Dock never appears.
    public static let hidden = DockSettings(autohide: true, autohideDelay: 100_000)

    /// The settings to restore on quit. A backup left by a crash wins, because `current` is then the taskbar's own change.
    public static func original(current: DockSettings, backup: DockSettings?) -> DockSettings {
        if let backup { return backup }
        return current == hidden ? DockSettings(autohide: nil, autohideDelay: nil) : current
    }
}
