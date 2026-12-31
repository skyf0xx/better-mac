import Darwin
import DeskCore
import Foundation

/// One finished change, with what is needed to take it back.
public enum UndoStep: Equatable, Sendable {
    /// A new item, such as a copy or a new folder.
    case made(URL)
    case moved(from: URL, to: URL)
    case trashed(from: URL, to: URL)
    /// A folder that was empty after its contents joined another one.
    case removedFolder(URL)
}

/// Takes changes back, the last one first. Never overwrites, and only the Trash receives what a copy made.
public enum FileUndo {
    @concurrent
    public static func run(_ steps: [UndoStep], control: TransferControl) async -> TransferResult {
        control.update { $0.isRunning = true }
        defer { control.update { $0.isRunning = false } }
        var result = TransferResult()
        for (index, step) in steps.enumerated().reversed() {
            // What a cancelled undo did not reach can still be undone.
            result.undo = Array(steps[...index])
            if control.isCancelled { break }
            do { try result.made.append(contentsOf: takeBack(step, control)) } catch where control.isCancelled {
                break
            } catch {
                let reason = (error as? DiskError)?.reason ?? error.localizedDescription
                result.failures.append(OperationFailure(name: name(of: step), reason: reason))
            }
            result.undo = Array(steps[..<index])
        }
        result.wasCancelled = control.isCancelled
        return result
    }

    /// Returns the items that are back in their old place.
    private static func takeBack(_ step: UndoStep, _ control: TransferControl) throws -> [URL] {
        control.update { $0.current = name(of: step) }
        switch step {
        case .made(let item):
            // Gone already means there is nothing left to undo.
            guard DiskCalls.exists(item) else { return [] }
            try FileManager.default.trashItem(at: item, resultingItemURL: nil)
            return []
        case .moved(let old, let new), .trashed(let old, let new):
            guard DiskCalls.exists(new) else { throw DiskError(code: ENOENT) }
            if DiskCalls.isSame(old, new) {
                // Only the spelling changed, such as upper and lower case.
                if Darwin.rename(new.path, old.path) != 0 { throw DiskError(code: errno) }
            } else {
                guard DiskCalls.exists(old.deletingLastPathComponent()) else { throw FolderGone() }
                try FileTransfer.deliver(new, to: old, kind: .move, replaces: false, control: control)
            }
            return [old]
        case .removedFolder(let folder):
            if !DiskCalls.exists(folder), mkdir(folder.path, 0o777) != 0 { throw DiskError(code: errno) }
            return []
        }
    }

    private static func name(of step: UndoStep) -> String {
        switch step {
        case .made(let item), .removedFolder(let item), .moved(let item, _), .trashed(let item, _): item.lastPathComponent
        }
    }

    private struct FolderGone: LocalizedError {
        var errorDescription: String? { "The folder it came from no longer exists." }
    }
}
