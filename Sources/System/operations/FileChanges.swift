import Darwin
import DeskCore
import Foundation

/// Creates, renames and trashes items.
public enum FileChanges {
    public enum NewItem: Sendable {
        case folder
        case textDocument

        var name: String {
            switch self {
            case .folder: "New folder"
            case .textDocument: "New Text Document.txt"
            }
        }
    }

    public static func make(_ item: NewItem, in folder: URL) throws(OperationProblem) -> URL {
        let name = FileNames.free(item.name, isFolder: item == .folder) { DiskCalls.exists(folder.appending(path: $0)) }
        let url = folder.appending(path: name)
        let result = switch item {
        case .folder: mkdir(url.path, 0o777)
        case .textDocument: open(url.path, O_CREAT | O_EXCL | O_WRONLY, 0o666)
        }
        guard result >= 0 else { throw OperationProblem(DiskError(code: errno).reason) }
        if item == .textDocument { close(result) }
        return url
    }

    /// Returns where the item is now.
    public static func rename(_ item: URL, to name: String) throws(OperationProblem) -> URL {
        if name == item.lastPathComponent { return item }
        if let problem = FileNames.problem(with: name) { throw OperationProblem(problem) }
        let target = item.deletingLastPathComponent().appending(path: name)
        do {
            // The same item under another spelling, such as a change of case.
            if DiskCalls.isSame(item, target) {
                if Darwin.rename(item.path, target.path) != 0 { throw DiskError(code: errno) }
            } else {
                try DiskCalls.rename(item, to: target)
            }
        } catch let error as DiskError {
            throw OperationProblem(error.reason)
        } catch {
            throw OperationProblem(error.localizedDescription)
        }
        return target
    }

    @concurrent
    public static func trash(_ items: [URL]) async -> (failures: [OperationFailure], undo: [UndoStep]) {
        var undo: [UndoStep] = []
        let failures = items.compactMap { item -> OperationFailure? in
            do {
                var trashed: NSURL?
                try FileManager.default.trashItem(at: item, resultingItemURL: &trashed)
                if let trashed { undo.append(.trashed(from: item, to: trashed as URL)) }
                return nil
            } catch let error as CocoaError where error.code == .featureUnsupported {
                return OperationFailure(name: item.lastPathComponent, reason: "This drive has no Recycle Bin.")
            } catch {
                return failure(item, error)
            }
        }
        return (failures, undo)
    }

    /// Deletes items in the Recycle Bin for good. Items anywhere else are refused.
    @concurrent
    public static func erase(_ items: [URL], in bin: URL = RecycleBin.folder) async -> [OperationFailure] {
        items.compactMap { item in
            guard item.standardizedFileURL.path.hasPrefix(bin.path + "/") else {
                return OperationFailure(name: item.lastPathComponent, reason: "It is not in the Recycle Bin.")
            }
            do {
                try FileManager.default.removeItem(at: item)
                return nil
            } catch {
                return failure(item, error)
            }
        }
    }

    private static func failure(_ item: URL, _ error: any Error) -> OperationFailure {
        let cause = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError
        let reason = cause?.domain == NSPOSIXErrorDomain ? DiskError(code: Int32(cause?.code ?? 0)).reason : error.localizedDescription
        return OperationFailure(name: item.lastPathComponent, reason: reason)
    }
}

public struct OperationProblem: Error, Equatable, Sendable {
    public let reason: String

    init(_ reason: String) { self.reason = reason }
}
