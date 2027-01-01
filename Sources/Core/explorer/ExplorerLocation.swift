import Foundation

/// Something a pane can show.
public enum ExplorerLocation: Codable, Hashable, Sendable {
    /// Quick access and recent files.
    case home
    /// The connected drives.
    case thisMac
    case folder(URL)
    /// A folder inside an archive, read-only. The archive's top is "".
    case archive(URL, inside: String)

    /// The same folder always makes the same location, however its URL was written.
    public static func at(_ folder: URL) -> ExplorerLocation {
        .folder(URL(filePath: folder.path, directoryHint: .isDirectory))
    }

    public var folder: URL? {
        if case .folder(let url) = self { url } else { nil }
    }

    public var archive: (file: URL, inside: String)? {
        if case .archive(let file, let inside) = self { (file, inside) } else { nil }
    }

    /// Nil for Home and This Mac. A folder inside an archive continues the archive's own path.
    var path: String? {
        switch self {
        case .home, .thisMac: nil
        case .folder(let url): url.path
        case .archive(let file, let inside): inside.isEmpty ? file.path : "\(file.path)/\(inside)"
        }
    }

    /// Home and This Mac, which are pages rather than lists of files.
    public var isPage: Bool { self == .home || self == .thisMac }

    /// The trail in the address bar, ending with this location.
    public func breadcrumbs(drives: [URL]) -> [ExplorerLocation] {
        if let archive {
            var trail = Self.at(archive.file.deletingLastPathComponent()).breadcrumbs(drives: drives)
            trail.append(.archive(archive.file, inside: ""))
            var path = ""
            for part in archive.inside.split(separator: "/") {
                path += path.isEmpty ? part : "/\(part)"
                trail.append(.archive(archive.file, inside: path))
            }
            return trail
        }
        guard let folder else { return [self] }
        return [.thisMac] + FolderPath.breadcrumbs(to: folder, drives: drives).map(Self.at)
    }

    /// A drive's top folder leads up to This Mac.
    public func parent(drives: [URL]) -> ExplorerLocation? {
        if archive != nil { return breadcrumbs(drives: drives).dropLast().last }
        guard let folder else { return nil }
        return FolderPath.parent(of: folder, drives: drives).map(Self.at) ?? .thisMac
    }
}
