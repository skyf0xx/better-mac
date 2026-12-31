import AppKit
import DeskCore
import DeskSystem

/// Runs file operations for every window, with their questions, progress and error messages.
@MainActor
final class FileOperations {
    static let shared = FileOperations()

    /// Short operations finish without a window flashing up.
    private static let quietTime = Duration.milliseconds(600)
    private static let undoLimit = 30
    private static let timeToFinish: TimeInterval = 1
    private static let timeToCancel: TimeInterval = 5

    let clipboard: FileClipboard
    /// The clipboard or the last undoable change is different.
    var onChange: () -> Void = {}
    /// The first path of each "Copy as path".
    var onCopyPath: (String) -> Void = { _ in }
    private var running: [TransferControl] = []
    private var done: [(name: String, steps: [UndoStep])] = []

    init(clipboard: FileClipboard = FileClipboard()) {
        self.clipboard = clipboard
    }

    /// The items shown faded because they are about to move.
    var cutPaths: Set<String> { clipboard.isCut ? Set(clipboard.files.map(\.path)) : [] }

    func put(_ files: [URL], isCut: Bool) {
        clipboard.write(files, isCut: isCut)
        onChange()
    }

    func putPaths(_ files: [URL]) {
        clipboard.write(files.map(\.path).joined(separator: "\n"))
        files.first.map { onCopyPath($0.path) }
        onChange()
    }

    /// Copies the clipboard's files, or moves them after a cut in Explorer or Finder. Returns the new items.
    func paste(into folder: URL, window: NSWindow?) async -> [URL] {
        let files = clipboard.files
        let isCut = clipboard.isCut
        let count = clipboard.changeCount
        let result = await transfer(isCut ? .move : .copy, files, into: folder, window: window)
        if isCut, !result.made.isEmpty, result.failures.isEmpty, !result.wasCancelled { clipboard.finishCut(changeCount: count) }
        onChange()
        return result.made
    }

    // MARK: Undo

    /// For example "Undo Move", or nil when there is nothing to undo.
    var undoTitle: String? { done.last.map { "Undo \($0.name)" } }

    func remember(_ name: String, _ steps: [UndoStep]) {
        guard !steps.isEmpty else { return }
        done.append((name, steps))
        if done.count > Self.undoLimit { done.removeFirst() }
        onChange()
    }

    /// Returns the items that are back in their old place.
    func undo(window: NSWindow?) async -> [URL] {
        guard let last = done.popLast() else { return [] }
        onChange()
        let result = await withProgress("Undoing \(last.name)", window: window) { control, _ in await FileUndo.run(last.steps, control: control) }
        if result.wasCancelled { remember(last.name, result.undo) }
        await report("put back", result.failures, window: window)
        return result.made
    }

    // MARK: Changes

    func transfer(_ kind: TransferKind, _ files: [URL], into folder: URL, window: NSWindow?) async -> TransferResult {
        let title = OperationText.progress(kind, count: files.count, folder: LocationNames.name(of: .at(folder)))
        let result = await withProgress(title, window: window) { control, progress in
            let plan = await TransferPlan.make(kind, files, into: folder, control: control)
            var choice = ClashChoice.skip
            if !plan.clashes.isEmpty, !control.isCancelled {
                progress.holdBack()
                guard let answer = await askAboutClashes(plan, window: progress.isVisible ? progress.window : window) else {
                    var stopped = TransferResult()
                    stopped.wasCancelled = true
                    return stopped
                }
                choice = answer
                progress.show(beside: window)
            }
            return await FileTransfer.run(plan, clashes: choice, control: control)
        }
        remember(kind == .copy ? "Copy" : "Move", result.undo)
        await report(kind == .copy ? "copied" : "moved", result.failures, window: window)
        return result
    }

    /// Runs work that may take a while, showing its progress when it does.
    func withProgress(
        _ title: String, window: NSWindow?, work: (TransferControl, TransferWindow) async -> TransferResult
    ) async -> TransferResult {
        let control = TransferControl()
        running.append(control)
        let progress = TransferWindow(title: title, control: control)
        progress.show(beside: window, after: Self.quietTime)
        defer {
            running.removeAll { $0 === control }
            progress.close()
        }
        return await work(control, progress)
    }

    /// Moves files to the Recycle Bin. Files that are already in it are deleted for good, after a confirmation.
    func trash(_ files: [URL], window: NSWindow?) async {
        if !files.isEmpty, files.allSatisfy(RecycleBin.contains) { return await erase(files, window: window) }
        let result = await FileChanges.trash(files)
        remember("Delete", result.undo)
        await report("deleted", result.failures, window: window)
    }

    func emptyBin(window: NSWindow?) async {
        guard await confirms("Empty the Recycle Bin?", button: "Empty Recycle Bin", window: window) else { return }
        do throws(OperationProblem) { try await RecycleBin.empty() } catch {
            await report("emptied", [OperationFailure(name: LocationNames.recycleBin, reason: error.reason)], window: window)
        }
    }

    private func erase(_ files: [URL], window: NSWindow?) async {
        let what = files.count == 1 ? "“\(files[0].lastPathComponent)”" : "these \(files.count) items"
        guard await confirms("Permanently delete \(what)?", button: "Delete", window: window) else { return }
        await report("deleted", await FileChanges.erase(files), window: window)
    }

    private func confirms(_ question: String, button: String, window: NSWindow?) async -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = question
        alert.informativeText = "This can’t be undone."
        alert.addButton(withTitle: button).hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        return await show(alert, in: window) == .alertFirstButtonReturn
    }

    func report(_ verb: String, _ failures: [OperationFailure], window: NSWindow?) async {
        guard !failures.isEmpty else { return }
        let text = OperationText.failure(verb, failures)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = text.title
        alert.informativeText = text.detail
        _ = await show(alert, in: window)
    }

    /// Gives running work a moment to finish, then stops it and waits until nothing half-made is left.
    func finishBeforeQuitting() {
        wait(Self.timeToFinish)
        running.forEach { $0.cancel() }
        wait(Self.timeToCancel)
    }

    private func wait(_ time: TimeInterval) {
        let end = Date(timeIntervalSinceNow: time)
        while running.contains(where: \.state.isRunning), Date() < end { usleep(20_000) }
    }

    private func askAboutClashes(_ plan: TransferPlan, window: NSWindow?) async -> ClashChoice? {
        let names = plan.clashes
        let isOne = names.count == 1
        let alert = NSAlert()
        alert.messageText = OperationText.clash(names: names, folder: LocationNames.name(of: .at(plan.folder)))
        alert.informativeText = "Files that are replaced go to the Recycle Bin."
        alert.addButton(withTitle: isOne ? "Replace the file" : "Replace the files")
        alert.addButton(withTitle: isOne ? "Skip this file" : "Skip these files")
        alert.addButton(withTitle: isOne ? "Keep both files" : "Keep both versions")
        alert.addButton(withTitle: "Cancel")
        return switch await show(alert, in: window) {
        case .alertFirstButtonReturn: .replace
        case .alertSecondButtonReturn: .skip
        case .alertThirdButtonReturn: .keepBoth
        default: nil
        }
    }

    private func show(_ alert: NSAlert, in window: NSWindow?) async -> NSApplication.ModalResponse {
        if let window, window.isVisible, window.attachedSheet == nil { return await alert.beginSheetModal(for: window) }
        // The taskbar's app is never in front by itself.
        NSApp.activate()
        return alert.runModal()
    }
}
