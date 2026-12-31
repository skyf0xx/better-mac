import Darwin
import DeskCore
import Foundation

/// Lists archives and takes files out of them.
public actor ArchiveReader {
    public static let shared = ArchiveReader()
    private static let quarantine = "com.apple.quarantine"
    /// Where single files are put so other apps can open them.
    private static let openedFiles = URL.temporaryDirectory.appending(path: "Explorer archives", directoryHint: .isDirectory)

    private var last: (file: URL, stamp: [Int64], index: ArchiveIndex)?

    /// Remembers the last archive, so moving through its folders is instant.
    public func index(of file: URL) async throws(ArchiveProblem) -> ArchiveIndex {
        guard let info = DiskCalls.info(file.resolvingSymlinksInPath()) else { throw .failed("It no longer exists.") }
        let stamp = [Int64(info.st_mtimespec.tv_sec), Int64(info.st_mtimespec.tv_nsec), Int64(info.st_size), Int64(info.st_ino)]
        if let last, last.file == file, last.stamp == stamp { return last.index }
        let index = try await Self.list(file)
        last = (file, stamp, index)
        return index
    }

    @concurrent
    private static func list(_ file: URL) async throws(ArchiveProblem) -> ArchiveIndex {
        let listing = try ArchiveTool.run(["-cf", "-", "--format=mtree", "--options=!all,type,size,time", "@\(file.path)"]) { !Task.isCancelled }
        return ArchiveIndex(listing: String(decoding: listing, as: UTF8.self))
    }

    /// Extracts everything to a new folder beside the archive. Nothing is left behind unless all of it worked.
    @concurrent
    public static func extract(_ file: URL, total: Int64, control: TransferControl) async throws(ArchiveProblem) -> URL {
        let parent = file.deletingLastPathComponent()
        guard FileTransfer.canChange(parent) else { throw .readOnlyFolder }
        control.update {
            $0.isRunning = true
            $0.total = total
            $0.current = file.lastPathComponent
        }
        defer { control.update { $0.isRunning = false } }
        let part = parent.appending(path: ".explorer-\(UUID().uuidString)", directoryHint: .isDirectory)
        guard mkdir(part.path, 0o777) == 0 else { throw .failed(DiskError(code: errno).reason) }
        defer { DiskCalls.discard(part) }
        var nextLook = Date()
        _ = try ArchiveTool.run(["-xf", file.path, "-C", part.path, "--passphrase", "-"]) {
            if Date() > nextLook {
                let started = Date()
                let done = DiskCalls.measure(part) { control.isCancelled }.bytes
                control.update { $0.done = done }
                // Archives with very many files take longer to measure, so they are measured less often.
                nextLook = Date(timeIntervalSinceNow: 0.2 + 4 * Date().timeIntervalSince(started))
            }
            return !control.isCancelled
        }
        let contents = (try? FileManager.default.contentsOfDirectory(at: part, includingPropertiesForKeys: nil)) ?? []
        guard let first = contents.first else { throw .failed("It is empty.") }
        passOnQuarantine(from: file, to: part)
        // A single folder inside would only make a folder within a folder.
        let made = contents.count == 1 && DiskCalls.isPlainFolder(first) ? first : part
        if made != part { chmod(made.path, (DiskCalls.info(made)?.st_mode ?? 0o755) & 0o777 | 0o700) }
        let name = FileNames.free(ArchiveFile.folderName(for: file), isFolder: true) { DiskCalls.exists(parent.appending(path: $0)) }
        let target = parent.appending(path: name, directoryHint: .isDirectory)
        do { try DiskCalls.rename(made, to: target) } catch { throw .failed(error.reason) }
        return target
    }

    /// Takes out one file for another app to open. The copy is read-only, because changes to it would not reach the archive.
    @concurrent
    public static func openableCopy(of path: String, in file: URL) async throws(ArchiveProblem) -> URL {
        let folder = openedFiles.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch { throw .failed(error.localizedDescription) }
        do throws(ArchiveProblem) {
            _ = try ArchiveTool.run(["-xf", file.path, "-C", folder.path, "--passphrase", "-", "--", ArchiveFile.literalPattern(path)])
        } catch {
            DiskCalls.discard(folder)
            throw error
        }
        let copy = folder.appending(path: path)
        guard DiskCalls.exists(copy) else {
            DiskCalls.discard(folder)
            throw .damaged
        }
        passOnQuarantine(from: file, to: folder)
        chmod(copy.path, 0o444)
        return copy
    }

    public static func removeOpenedFiles() { DiskCalls.discard(openedFiles) }

    /// macOS checks downloaded files before they run. Files out of a downloaded archive must not lose that check.
    private static func passOnQuarantine(from file: URL, to folder: URL) {
        let size = getxattr(file.path, quarantine, nil, 0, 0, 0)
        guard size > 0 else { return }
        var mark = [UInt8](repeating: 0, count: size)
        guard getxattr(file.path, quarantine, &mark, size, 0, 0) == size else { return }
        FileManager.default.enumerator(atPath: folder.path)?.forEach { name in
            guard let name = name as? String, let info = DiskCalls.info(folder.appending(path: name)), info.st_mode & S_IFMT != S_IFLNK else { return }
            let path = folder.appending(path: name).path
            if setxattr(path, quarantine, mark, size, 0, XATTR_NOFOLLOW) == 0 { return }
            chmod(path, info.st_mode & 0o777 | 0o200)
            setxattr(path, quarantine, mark, size, 0, XATTR_NOFOLLOW)
            chmod(path, info.st_mode & 0o777)
        }
    }
}
