import Darwin
import DeskCore
import Foundation

/// Finds items by name in the folders below a folder. The folder's own items are left to its listing.
public enum FolderSearch {
    /// Large enough to be useful, small enough to stay quick to show.
    public static let limit = 5_000
    private static let batchTime: TimeInterval = 0.25
    /// The start-up drive shows other drives and its own data a second time here.
    private static let repeated: Set<String> = ["/System/Volumes", "/Volumes"]

    /// Delivers matches in batches as they are found. Stops when nobody listens any more.
    public static func matches(_ filter: NameFilter, below folder: URL, showsHidden: Bool) -> AsyncStream<[FolderItem]> {
        AsyncStream { stream in
            let work = Task.detached(priority: .userInitiated) {
                walk(filter, folder, showsHidden) { stream.yield($0) }
                stream.finish()
            }
            stream.onTermination = { _ in work.cancel() }
        }
    }

    private static func walk(_ filter: NameFilter, _ folder: URL, _ showsHidden: Bool, deliver: ([FolderItem]) -> Void) {
        guard let start = strdup(folder.path) else { return }
        defer { free(start) }
        var paths: [UnsafeMutablePointer<CChar>?] = [start, nil]
        guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR, nil) else { return }
        defer { fts_close(tree) }
        var batch: [FolderItem] = [], found = 0, delivered = Date()
        while found < limit, !Task.isCancelled, let entry = fts_read(tree) {
            let kind = Int32(entry.pointee.fts_info), level = Int(entry.pointee.fts_level)
            guard level > 0, kind != FTS_DP, kind != FTS_DNR, kind != FTS_ERR else { continue }
            let url = URL(filePath: String(cString: entry.pointee.fts_path))
            let name = url.lastPathComponent
            let isHidden = name.hasPrefix(".") || entry.pointee.fts_statp.pointee.st_flags & UInt32(UF_HIDDEN) != 0
            let isFolder = kind == FTS_D
            if isFolder, isHidden && !showsHidden || repeated.contains(url.path) || isPackage(url) { fts_set(tree, entry, FTS_SKIP) }
            guard level > 1, !isHidden || showsHidden, filter.matches(name) else { continue }
            batch.append(FolderReader.item(url))
            found += 1
            if Date().timeIntervalSince(delivered) > batchTime {
                deliver(batch)
                batch = []
                delivered = Date()
            }
        }
        if !batch.isEmpty, !Task.isCancelled { deliver(batch) }
    }

    /// Apps and other packages count as one item. All of them have an extension, which saves asking about most folders.
    private static func isPackage(_ folder: URL) -> Bool {
        !folder.pathExtension.isEmpty && (try? folder.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
    }
}
