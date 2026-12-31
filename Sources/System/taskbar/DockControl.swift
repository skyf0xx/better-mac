import AppKit
import DeskCore

/// Reads and changes the macOS Dock's own preferences.
@MainActor
public enum DockControl {
    private static let domain = "com.apple.dock" as CFString
    private static let autohide = "autohide" as CFString
    private static let delay = "autohide-delay" as CFString
    private static let tileSize = "tilesize" as CFString

    public static func current() -> DockSettings {
        CFPreferencesAppSynchronize(domain)
        return DockSettings(
            autohide: (CFPreferencesCopyAppValue(autohide, domain) as? NSNumber)?.boolValue,
            autohideDelay: (CFPreferencesCopyAppValue(delay, domain) as? NSNumber)?.doubleValue,
            tileSize: (CFPreferencesCopyAppValue(tileSize, domain) as? NSNumber)?.doubleValue
        )
    }

    /// The Dock reads these preferences only when it starts, so a change restarts it.
    public static func apply(_ settings: DockSettings) {
        guard settings != current() else { return }
        CFPreferencesSetAppValue(autohide, settings.autohide.map { $0 as CFBoolean }, domain)
        CFPreferencesSetAppValue(delay, settings.autohideDelay.map { $0 as CFNumber }, domain)
        CFPreferencesSetAppValue(tileSize, settings.tileSize.map { $0 as CFNumber }, domain)
        CFPreferencesAppSynchronize(domain)
        NSRunningApplication.runningApplications(withBundleIdentifier: domain as String).forEach { kill($0.processIdentifier, SIGTERM) }
    }
}
