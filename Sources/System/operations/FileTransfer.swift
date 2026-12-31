import Darwin
import DeskCore
import Foundation

public struct TransferResult: Equatable, Sendable {
    /// The new items directly in the destination folder.
    public var made: [URL] = []
    public var failures: [OperationFailure] = []
    public var wasCancelled = false
    /// How to take the finished part back.
    public var undo: [UndoStep] = []

    public init() {}
}

/// Carries out a copy or move.
///
/// A copy is written under a hidden name beside its target and renamed when it is complete, so a target is never half
/// written. A replaced item goes to the Trash. A move to another drive removes the source only after its copy is in place.
public enum FileTransfer {
    private struct Stop: Error {
        let reason: String
    }

    public static func isOnOneDrive(_ a: URL, _ b: URL) -> Bool {
        guard let a = DiskCalls.info(a), let b = DiskCalls.info(b) else { return false }
        return a.st_dev == b.st_dev
    }

    /// Whether the user may add, rename and remove items in a folder.
    public static func canChange(_ folder: URL) -> Bool { access(folder.path, W_OK) == 0 }

    @concurrent
    public static func run(_ plan: TransferPlan, clashes choice: ClashChoice, control: TransferControl) async -> TransferResult {
        control.update { $0.isRunning = true }
        defer { control.update { $0.isRunning = false } }
        var result = TransferResult()
        result.failures = plan.failures
        var done: Int64 = 0
        for item in plan.items {
            if control.isCancelled { break }
            if item.clash != .none, choice == .skip { continue }
            control.update { $0.current = item.source.lastPathComponent }
            do {
                let target = try carryOut(item, kind: plan.kind, choice: choice, control: control, before: done, undo: &result.undo)
                let top = plan.folder.appending(path: target.pathComponents[plan.folder.pathComponents.count])
                if !result.made.contains(top) { result.made.append(top) }
            } catch where control.isCancelled {
                break
            } catch {
                let reason = (error as? Stop)?.reason ?? (error as? DiskError)?.reason ?? error.localizedDescription
                result.failures.append(OperationFailure(name: item.source.lastPathComponent, reason: reason))
            }
            done += item.bytes
            control.update { $0.done = done }
        }
        result.wasCancelled = control.isCancelled
        if plan.kind == .move, !result.wasCancelled {
            for folder in plan.merged where removeIfEmpty(folder) { result.undo.append(.removedFolder(folder)) }
        }
        return result
    }

    private static func carryOut(
        _ item: TransferPlan.Item, kind: TransferKind, choice: ClashChoice, control: TransferControl, before: Int64,
        undo: inout [UndoStep]
    ) throws -> URL {
        let replaces = item.clash == .sameName && choice == .replace
        let parent = item.target.deletingLastPathComponent()
        var target = item.target
        if item.clash != .none, !replaces {
            let name = FileNames.free(target.lastPathComponent, isFolder: DiskCalls.isPlainFolder(item.source)) {
                DiskCalls.exists(parent.appending(path: $0))
            }
            target = parent.appending(path: name)
        }
        let trashed = try deliver(item.source, to: target, kind: kind, replaces: replaces, control: control, before: before)
        if let trashed { undo.append(.trashed(from: target, to: trashed)) }
        undo.append(kind == .move ? .moved(from: item.source, to: target) : .made(target))
        return target
    }

    /// Puts one item at its target. Returns where a replaced item is in the Trash.
    @discardableResult
    static func deliver(
        _ source: URL, to target: URL, kind: TransferKind, replaces: Bool, control: TransferControl, before: Int64 = 0
    ) throws -> URL? {
        let parent = target.deletingLastPathComponent()
        if kind == .move {
            if isOnOneDrive(source, parent) {
                do { return try place(source, at: target, replaces: replaces) } catch let error as DiskError where error.code == EXDEV {}
            }
            try checkRemovable(source)
        }
        let part = parent.appending(path: ".explorer-\(UUID().uuidString)")
        let copier = TreeCopy(report: { bytes in control.update { $0.done = before + bytes } }, isStopped: { control.isCancelled })
        try copier.copy(source, to: part)
        let isComplete = kind == .copy || DiskCalls.measure(part).count >= DiskCalls.measure(source).count
        guard isComplete else {
            DiskCalls.discard(part)
            throw Stop(reason: "It changed while it was being moved.")
        }
        let trashed: URL?
        do {
            // A locked copy cannot be renamed, so its lock goes back on afterwards.
            let flags = DiskCalls.info(part)?.st_flags ?? 0
            if flags != 0 { lchflags(part.path, 0) }
            trashed = try place(part, at: target, replaces: replaces)
            if flags != 0 { lchflags(target.path, flags) }
        } catch {
            DiskCalls.discard(part)
            throw error
        }
        if kind == .move {
            do { try FileManager.default.removeItem(at: source) } catch {
                throw Stop(reason: "It was copied, but the original could not be removed.")
            }
        }
        return trashed
    }

    /// Puts a finished item in place. A failure leaves both the item and whatever it would have replaced where they were.
    /// Returns where the replaced item is in the Trash.
    private static func place(_ item: URL, at target: URL, replaces: Bool) throws -> URL? {
        guard replaces, DiskCalls.exists(target) else {
            try DiskCalls.rename(item, to: target)
            return nil
        }
        var trashed: NSURL?
        var aside: URL?
        do {
            try FileManager.default.trashItem(at: target, resultingItemURL: &trashed)
        } catch {
            // Some network and external drives have no Trash.
            let hidden = target.deletingLastPathComponent().appending(path: ".explorer-\(UUID().uuidString)")
            try DiskCalls.rename(target, to: hidden)
            aside = hidden
        }
        do {
            try DiskCalls.rename(item, to: target)
        } catch {
            if let kept = aside ?? trashed as URL? { try DiskCalls.rename(kept, to: target) }
            throw error
        }
        if let aside { DiskCalls.discard(aside) }
        return trashed as URL?
    }

    /// Finds out before copying whether the source could be removed afterwards.
    private static func checkRemovable(_ source: URL) throws {
        guard let info = DiskCalls.info(source) else { throw DiskError(code: ENOENT) }
        if info.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE) != 0 { throw DiskError(code: EPERM) }
        if !canChange(source.deletingLastPathComponent()) { throw DiskError(code: EACCES) }
    }

    private static func removeIfEmpty(_ folder: URL) -> Bool {
        let left = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        if left == [".DS_Store"] { try? FileManager.default.removeItem(at: folder.appending(path: ".DS_Store")) }
        // Fails when anything is left, which is what keeps skipped files safe.
        return rmdir(folder.path) == 0
    }
}
