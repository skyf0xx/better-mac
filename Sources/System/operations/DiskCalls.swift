import Darwin
import Foundation

/// A failed file call, with a reason the user can act on.
struct DiskError: Error, Equatable {
    let code: Int32

    var reason: String {
        switch code {
        case ENOENT: "It no longer exists."
        case EEXIST, ENOTEMPTY: "An item with that name already exists."
        case EACCES: "You don’t have permission to change it."
        case EPERM: "macOS didn’t allow it. The item may be locked or protected."
        case EROFS: "The drive is read-only."
        case ENOSPC, EDQUOT: "There isn’t enough space on the drive."
        case EFBIG: "It is too large for the drive’s format."
        case ENAMETOOLONG: "Its name is too long for the drive."
        case EILSEQ, EINVAL: "The drive doesn’t allow that name."
        default: String(cString: strerror(code)) + "."
        }
    }
}

/// The few file calls the operations are built from. None of them follows links.
enum DiskCalls {
    static func info(_ url: URL) -> stat? {
        var info = stat()
        return lstat(url.path, &info) == 0 ? info : nil
    }

    static func exists(_ url: URL) -> Bool { info(url) != nil }

    static func isSame(_ a: URL, _ b: URL) -> Bool {
        guard let a = info(a), let b = info(b) else { return false }
        return a.st_dev == b.st_dev && a.st_ino == b.st_ino
    }

    /// A folder the user browses into. Links and packages are single items.
    static func isPlainFolder(_ url: URL) -> Bool {
        guard let info = info(url), info.st_mode & S_IFMT == S_IFDIR else { return false }
        return (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) != true
    }

    /// Renames, and fails rather than overwrite anything.
    static func rename(_ from: URL, to target: URL) throws(DiskError) {
        if renamex_np(from.path, target.path, UInt32(RENAME_EXCL)) == 0 { return }
        guard errno == ENOTSUP || errno == EINVAL else { throw DiskError(code: errno) }
        // Some drive formats, such as ExFAT, cannot refuse to overwrite by themselves.
        if exists(target) { throw DiskError(code: EEXIST) }
        if Darwin.rename(from.path, target.path) != 0 { throw DiskError(code: errno) }
    }

    /// Everything inside a folder, itself included.
    static func measure(_ url: URL, isStopped: () -> Bool = { false }) -> (count: Int, bytes: Int64) {
        guard let own = info(url) else { return (0, 0) }
        guard own.st_mode & S_IFMT == S_IFDIR else { return (1, Int64(own.st_size)) }
        var total = (count: 1, bytes: Int64(0))
        guard let walker = FileManager.default.enumerator(atPath: url.path) else { return total }
        while let name = walker.nextObject() as? String, !isStopped() {
            total.count += 1
            if let info = info(url.appending(path: name)), info.st_mode & S_IFMT != S_IFDIR { total.bytes += Int64(info.st_size) }
        }
        return total
    }

    /// Removes an item this app made itself, even when it was copied from something locked.
    static func discard(_ made: URL) {
        unlock(made)
        FileManager.default.enumerator(atPath: made.path)?.forEach { name in
            if let name = name as? String { unlock(made.appending(path: name)) }
        }
        try? FileManager.default.removeItem(at: made)
    }

    private static func unlock(_ url: URL) {
        guard let info = info(url) else { return }
        if info.st_flags != 0 { lchflags(url.path, 0) }
        if info.st_mode & S_IFMT == S_IFDIR { chmod(url.path, 0o700) }
    }
}
