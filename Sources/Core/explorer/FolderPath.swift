import Foundation

/// Works out places from a folder's path.
public enum FolderPath {
    /// The folder's drive and every folder below it, ending with the folder itself.
    public static func breadcrumbs(to folder: URL, drives: [URL]) -> [URL] {
        let drive = drive(of: folder, drives: drives)
        var trail = [folder]
        while let last = trail.last, last.path != drive.path, last.path != "/" { trail.append(last.deletingLastPathComponent()) }
        return trail.reversed()
    }

    /// Nil at the top of a drive.
    public static func parent(of folder: URL, drives: [URL]) -> URL? {
        folder.path == drive(of: folder, drives: drives).path ? nil : folder.deletingLastPathComponent()
    }

    public static func contains(_ folder: URL, in ancestor: URL) -> Bool {
        let path = ancestor.path
        return folder.path == path || folder.path.hasPrefix(path == "/" ? "/" : path + "/")
    }

    private static func drive(of folder: URL, drives: [URL]) -> URL {
        drives.filter { contains(folder, in: $0) }.max { $0.path.count < $1.path.count } ?? URL(filePath: "/")
    }
}
