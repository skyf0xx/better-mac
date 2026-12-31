import AppKit
import UniformTypeIdentifiers

/// Which app opens folders and answers "Show in Finder" for the rest of the Mac.
@MainActor
public enum DefaultFileManager {
    public struct Setting: Codable, Equatable, Sendable {
        /// Nil means Finder.
        public var viewer: String?
        public var folderApp: URL?

        public init(viewer: String?, folderApp: URL?) {
            self.viewer = viewer
            self.folderApp = folderApp
        }
    }

    private static let viewerKey = "NSFileViewer" as CFString

    public static func current() -> Setting {
        let viewer = CFPreferencesCopyValue(viewerKey, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return Setting(viewer: viewer as? String, folderApp: NSWorkspace.shared.urlForApplication(toOpen: .folder))
    }

    /// Apps that are already running notice after they restart.
    public static func apply(_ setting: Setting) async throws {
        if let app = setting.folderApp { try await NSWorkspace.shared.setDefaultApplication(at: app, toOpen: .folder) }
        CFPreferencesSetValue(viewerKey, setting.viewer as CFString?, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
}
