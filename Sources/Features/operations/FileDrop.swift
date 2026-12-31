import AppKit
import DeskCore
import DeskSystem

/// Files being dragged over Explorer.
@MainActor
enum FileDrop {
    static let types: [NSPasteboard.PasteboardType] = [.fileURL]
    /// What another place may do with files dragged out of Explorer.
    static let offered: NSDragOperation = [.copy, .move, .generic]

    private static var last: (drag: Int, files: [URL]) = (0, [])

    static func files(_ drag: any NSDraggingInfo) -> [URL] {
        if last.drag != drag.draggingSequenceNumber {
            let found = drag.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            last = (drag.draggingSequenceNumber, found as? [URL] ?? [])
        }
        return last.files
    }

    static func kind(_ drag: any NSDraggingInfo, into folder: URL) -> TransferKind? {
        let files = files(drag)
        guard let first = files.first, FileTransfer.canChange(folder) else { return nil }
        let allowed = drag.draggingSourceOperationMask
        let held = NSEvent.modifierFlags
        let rule = DropRule(
            allowsCopy: allowed.contains(.copy), allowsMove: allowed.contains(.move) || allowed.contains(.generic),
            holdsOption: held.contains(.option), holdsCommand: held.contains(.command)
        )
        return rule.kind(sources: files, folder: folder, isSameDrive: FileTransfer.isOnOneDrive(first, folder))
    }

    /// The pointer badge for the drop. Command limits a drag to its generic operation, which here is a move.
    static func operation(_ drag: any NSDraggingInfo, into folder: URL?) -> NSDragOperation {
        if let folder, RecycleBin.isBin(folder) { return deletion(drag) }
        guard let folder, let kind = kind(drag, into: folder) else { return [] }
        if kind == .copy { return .copy }
        return drag.draggingSourceOperationMask.contains(.move) ? .move : .generic
    }

    /// The pointer badge for a drop on the Recycle Bin. Nothing happens to items that are already in it.
    static func deletion(_ drag: any NSDraggingInfo) -> NSDragOperation {
        let files = files(drag), allowed = drag.draggingSourceOperationMask
        guard !files.isEmpty, !files.contains(where: RecycleBin.contains) else { return [] }
        return [NSDragOperation.move, .generic, .delete].first(where: allowed.contains) ?? []
    }

    /// Starts the work and returns at once, so the app the files came from is not kept waiting.
    static func accept(_ drag: any NSDraggingInfo, into folder: URL?, window: NSWindow?, done: @escaping @MainActor ([URL]) -> Void = { _ in }) -> Bool {
        let files = files(drag)
        if let folder, RecycleBin.isBin(folder) {
            guard deletion(drag) != [] else { return false }
            Task { await FileOperations.shared.trash(files, window: window) }
            return true
        }
        guard let folder, let kind = kind(drag, into: folder) else { return false }
        Task { done(await FileOperations.shared.transfer(kind, files, into: folder, window: window).made) }
        return true
    }
}
