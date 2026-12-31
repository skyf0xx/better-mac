import Foundation

/// Something a pane can show.
public enum ExplorerLocation: Codable, Hashable, Sendable {
    /// Quick access and recent files.
    case home
    /// The connected drives.
    case thisMac
    case folder(URL)

    /// The same folder always makes the same location, however its URL was written.
    public static func at(_ folder: URL) -> ExplorerLocation {
        .folder(URL(filePath: folder.path, directoryHint: .isDirectory))
    }

    public var folder: URL? {
        if case .folder(let url) = self { url } else { nil }
    }

    /// The trail in the address bar, ending with this location.
    public func breadcrumbs(drives: [URL]) -> [ExplorerLocation] {
        guard let folder else { return [self] }
        return [.thisMac] + FolderPath.breadcrumbs(to: folder, drives: drives).map(Self.at)
    }

    /// A drive's top folder leads up to This Mac.
    public func parent(drives: [URL]) -> ExplorerLocation? {
        guard let folder else { return nil }
        return FolderPath.parent(of: folder, drives: drives).map(Self.at) ?? .thisMac
    }
}
