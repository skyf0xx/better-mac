import DeskCore
import Foundation

/// The user's Downloads folder.
public enum DownloadsFolder {
    public static let url = URL.downloadsDirectory

    public static func recent() throws -> [Download] { try recent(in: url) }

    /// Throws when macOS keeps this app out of the folder.
    static func recent(in folder: URL) throws -> [Download] {
        let keys: Set<URLResourceKey> = [.addedToDirectoryDateKey, .creationDateKey]
        let found = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        return Downloads.recent(found.compactMap { file in
            let values = try? file.resourceValues(forKeys: keys)
            // Some drives do not record when a file arrived. An item that vanishes while it is read has no date at all.
            guard let added = values?.addedToDirectoryDate ?? values?.creationDate else { return nil }
            return Download(url: file, name: file.lastPathComponent, added: added)
        })
    }
}
