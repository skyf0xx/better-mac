import DeskCore
import Foundation

/// What a copy or move will do, worked out before anything changes.
public struct TransferPlan: Sendable {
    enum Clash: Sendable {
        case none
        case sameName
        /// A file meets a folder of the same name. Neither may replace the other, so both are kept.
        case differentKind
    }

    struct Item: Sendable {
        let source: URL
        let target: URL
        let clash: Clash
        let bytes: Int64
    }

    public let kind: TransferKind
    public let folder: URL
    var items: [Item] = []
    /// Source folders whose contents join an existing folder, innermost first.
    var merged: [URL] = []
    public internal(set) var failures: [OperationFailure] = []

    /// The names the user has to decide about.
    public var clashes: [String] { items.filter { $0.clash == .sameName }.map(\.source.lastPathComponent) }

    @concurrent
    public static func make(_ kind: TransferKind, _ sources: [URL], into folder: URL, control: TransferControl) async -> TransferPlan {
        var plan = TransferPlan(kind: kind, folder: folder)
        var names = Set<String>()
        let home = folder.resolvingSymlinksInPath()
        for source in sources where !control.isCancelled {
            let name = source.lastPathComponent
            let parent = source.deletingLastPathComponent().resolvingSymlinksInPath()
            if DiskCalls.isPlainFolder(source), FolderPath.contains(home, in: parent.appending(path: name)) {
                plan.failures.append(OperationFailure(name: name, reason: "The destination is inside this folder."))
            } else if DiskCalls.isSame(parent, home) {
                guard kind == .copy else { continue }
                let copy = FileNames.copy(of: name, isFolder: DiskCalls.isPlainFolder(source)) {
                    names.contains($0) || DiskCalls.exists(folder.appending(path: $0))
                }
                names.insert(copy)
                plan.add(source, target: folder.appending(path: copy), clash: .none, control)
            } else {
                plan.add(source, to: folder, control)
            }
        }
        control.update { $0.total = plan.items.reduce(0) { $0 + $1.bytes } }
        return plan
    }

    private mutating func add(_ source: URL, to folder: URL, _ control: TransferControl) {
        let target = folder.appending(path: source.lastPathComponent)
        guard DiskCalls.exists(source) else {
            failures.append(OperationFailure(name: source.lastPathComponent, reason: "It no longer exists."))
            return
        }
        guard DiskCalls.exists(target) else { return add(source, target: target, clash: .none, control) }
        let kinds = (DiskCalls.isPlainFolder(source), DiskCalls.isPlainFolder(target))
        guard kinds == (true, true) else { return add(source, target: target, clash: kinds == (false, false) ? .sameName : .differentKind, control) }
        do {
            for child in try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) where !control.isCancelled {
                // Finder's own view settings are not worth a question.
                if child.lastPathComponent == ".DS_Store", DiskCalls.exists(target.appending(path: ".DS_Store")) { continue }
                add(child, to: target, control)
            }
            merged.append(source)
        } catch {
            failures.append(OperationFailure(name: source.lastPathComponent, reason: "It can’t be read."))
        }
    }

    private mutating func add(_ source: URL, target: URL, clash: Clash, _ control: TransferControl) {
        let isRename = kind == .move && FileTransfer.isOnOneDrive(source, target.deletingLastPathComponent())
        let bytes = isRename ? 0 : DiskCalls.measure(source) { control.isCancelled }.bytes
        items.append(Item(source: source, target: target, clash: clash, bytes: bytes))
    }
}
