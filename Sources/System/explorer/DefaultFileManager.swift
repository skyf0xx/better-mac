import AppKit

/// Which app answers "Show in Finder" for the rest of the Mac.
///
/// macOS always opens a plain folder in Finder and refuses another app for it.
@MainActor
public enum DefaultFileManager {
    public struct Setting: Codable, Equatable, Sendable {
        /// Nil means Finder.
        public var viewer: String?

        public init(viewer: String?) {
            self.viewer = viewer
        }
    }

    private static let viewerKey = "NSFileViewer" as CFString

    public static func current() -> Setting {
        let viewer = CFPreferencesCopyValue(viewerKey, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return Setting(viewer: viewer as? String)
    }

    /// Apps that are already running notice after they restart.
    public static func apply(_ setting: Setting) {
        CFPreferencesSetValue(viewerKey, setting.viewer as CFString?, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    public static func isInstalled(_ bundleID: String) -> Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }
}
