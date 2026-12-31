import AppKit
import DeskCore

/// Names and icons of apps, looked up once each.
@MainActor
final class AppIcons {
    private var icons: [String: NSImage] = [:]
    private var names: [String: String] = [:]

    func icon(of id: TaskbarItemID) -> NSImage {
        if let icon = icons[id.bundleID] { return icon }
        let icon = url(of: id).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .application)
        icon.size = NSSize(width: 64, height: 64)
        icons[id.bundleID] = icon
        return icon
    }

    func name(of id: TaskbarItemID) -> String {
        let name = names[id.bundleID] ?? url(of: id).map(Self.name) ?? id.bundleID
        names[id.bundleID] = name
        return id.profile.map { "\(name) – \($0)" } ?? name
    }

    /// Finder may be set to show file extensions, which does not belong on a button.
    private static func name(_ url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private func url(of id: TaskbarItemID) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id.bundleID)
    }
}
