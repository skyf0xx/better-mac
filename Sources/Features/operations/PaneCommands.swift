import AppKit
import DeskCore
import DeskSystem

/// File operations on what a pane shows.
extension PaneController: NSMenuItemValidation {
    var availableCommands: Set<FileCommand> {
        let folder = location.folder
        return FileCommand.available(
            in: folder != nil, isWritable: folder.map(FileTransfer.canChange) ?? false, selected: selectedItems.count,
            holdsFiles: FileOperations.shared.clipboard.holdsFiles
        )
    }

    func perform(_ command: FileCommand) {
        guard availableCommands.contains(command), let folder = location.folder else { return }
        let chosen = selectedItems.map(\.url)
        switch command {
        case .newFolder: make(.folder, in: folder)
        case .newTextDocument: make(.textDocument, in: folder)
        case .cut: FileOperations.shared.put(chosen, isCut: true)
        case .copy: FileOperations.shared.put(chosen, isCut: false)
        case .paste: paste(into: folder)
        case .rename: renameSelection()
        case .delete:
            Task { [weak self] in
                await FileOperations.shared.trash(chosen, window: self?.view.window)
                self?.searchAgain()
            }
        case .copyPath: FileOperations.shared.putPaths(chosen.isEmpty ? [folder] : chosen)
        case .properties:
            guard !FileProperties.show(chosen.isEmpty ? [folder] : chosen) else { return }
            let failure = OperationFailure(name: LocationNames.name(of: location), reason: "Finder did not answer.")
            Task { await FileOperations.shared.report("shown", [failure], window: view.window) }
        }
    }

    func undoLast() {
        Task { [weak self] in
            let back = await FileOperations.shared.undo(window: self?.view.window)
            guard let self, let folder = location.folder else { return }
            searchAgain()
            reveal(back.filter { $0.deletingLastPathComponent().path == folder.path }, in: folder)
        }
    }

    func paste(into folder: URL) {
        Task { [weak self] in
            let made = await FileOperations.shared.paste(into: folder, window: self?.view.window)
            self?.reveal(made, in: folder)
        }
    }

    /// Selects new items once the pane lists them, if it still shows their folder.
    func reveal(_ made: [URL], in folder: URL) {
        guard !made.isEmpty, location.folder?.path == folder.path else { return }
        load(selecting: Set(made.map(\.path)))
    }

    func finishRename(_ item: FolderItem, to name: String) {
        do throws(OperationProblem) {
            let renamed = try FileChanges.rename(item.url, to: name)
            if renamed != item.url { FileOperations.shared.remember("Rename", [.moved(from: item.url, to: renamed)]) }
            reveal([renamed], in: renamed.deletingLastPathComponent())
            searchAgain()
        } catch {
            let failure = OperationFailure(name: item.name, reason: error.reason)
            Task { await FileOperations.shared.report("renamed", [failure], window: view.window) }
        }
    }

    private func make(_ item: FileChanges.NewItem, in folder: URL) {
        do throws(OperationProblem) {
            let made = try FileChanges.make(item, in: folder)
            FileOperations.shared.remember("New", [.made(made)])
            load(selecting: [made.path], renaming: true)
        } catch {
            let failure = OperationFailure(name: LocationNames.name(of: location), reason: error.reason)
            Task { await FileOperations.shared.report("changed", [failure], window: view.window) }
        }
    }

    // MARK: Edit menu

    @objc func cut(_ sender: Any?) { perform(.cut) }
    @objc func copy(_ sender: Any?) { perform(.copy) }
    @objc func paste(_ sender: Any?) { perform(.paste) }

    /// While a name is being typed, undo belongs to the text.
    @objc func undo(_ sender: Any?) {
        if let text = view.window?.firstResponder as? NSText { text.undoManager?.undo() } else { undoLast() }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)):
            if let text = view.window?.firstResponder as? NSText { return text.undoManager?.canUndo == true }
            item.title = FileOperations.shared.undoTitle ?? "Undo"
            return FileOperations.shared.undoTitle != nil
        case #selector(cut(_:)): return availableCommands.contains(.cut)
        case #selector(copy(_:)): return availableCommands.contains(.copy)
        case #selector(paste(_:)): return availableCommands.contains(.paste)
        default: return true
        }
    }
}
