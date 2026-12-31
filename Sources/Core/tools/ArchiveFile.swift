import Foundation

/// Which files open as archives, and what their contents are extracted to.
public enum ArchiveFile {
    /// Longer endings first, so "a.tar.gz" loses both parts.
    private static let endings = [
        ".tar.bz2", ".tar.zst", ".tar.gz", ".tar.xz", ".tbz2", ".tbz", ".tgz", ".txz", ".tar", ".zip", ".7z",
    ]

    public static func isArchive(_ file: URL) -> Bool { ending(of: file.lastPathComponent) != nil }

    /// "Photos.tar.gz" becomes "Photos".
    public static func folderName(for file: URL) -> String {
        let name = file.lastPathComponent
        return ending(of: name).map { String(name.dropLast($0.count)) } ?? name
    }

    /// Extraction takes names as patterns, so characters with a meaning there are marked as plain.
    public static func literalPattern(_ path: String) -> String {
        path.reduce(into: "") { $0 += "*?[]\\".contains($1) ? "\\\($1)" : String($1) }
    }

    private static func ending(of name: String) -> String? {
        let name = name.lowercased()
        return endings.first { name.hasSuffix($0) && name.count > $0.count }
    }
}
