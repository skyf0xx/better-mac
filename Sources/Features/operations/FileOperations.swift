import AppKit
import DeskCore
import DeskSystem

/// Runs file operations for every window, with their questions, progress and error messages.
@MainActor
final class FileOperations {
    static let shared = FileOperations()

    /// Short operations finish without a window flashing up.
    private static let quietTime = Duration.milliseconds(600)
    private static let timeToFinish: TimeInterval = 1
    private static let timeToCancel: TimeInterval = 5

    let clipboard: FileClipboard
    var onClipboardChange: () -> Void = {}
    private var running: [TransferControl] = []

    init(clipboard: FileClipboard = FileClipboard()) {
        self.clipboard = clipboard
    }

    /// The items shown faded because they are about to move.
    var cutPaths: Set<String> { clipboard.isCut ? Set(clipboard.files.map(\.path)) : [] }

    func put(_ files: [URL], isCut: Bool) {
        clipboard.write(files, isCut: isCut)
        onClipboardChange()
    }

    func putPaths(_ files: [URL]) {
        clipboard.write(files.map(\.path).joined(separator: "\n"))
        onClipboardChange()
    }

    /// Copies the clipboard's files, or moves them after a cut in Explorer or Finder. Returns the new items.
    func paste(into folder: URL, window: NSWindow?) async -> [URL] {
        let files = clipboard.files
        let isCut = clipboard.isCut
        let count = clipboard.changeCount
        let result = await transfer(isCut ? .move : .copy, files, into: folder, window: window)
        if isCut, !result.made.isEmpty, result.failures.isEmpty, !result.wasCancelled { clipboard.finishCut(changeCount: count) }
        onClipboardChange()
        return result.made
    }

    func transfer(_ kind: TransferKind, _ files: [URL], into folder: URL, window: NSWindow?) async -> TransferResult {
        let control = TransferControl()
        running.append(control)
        defer { running.removeAll { $0 === control } }
        let title = OperationText.progress(kind, count: files.count, folder: LocationNames.name(of: .at(folder)))
        let progress = TransferWindow(title: title, control: control)
        let appearance = Task {
            try await Task.sleep(for: Self.quietTime)
            progress.show(beside: window)
        }
        defer {
            appearance.cancel()
            progress.close()
        }
        let plan = await TransferPlan.make(kind, files, into: folder, control: control)
        var choice = ClashChoice.skip
        if !plan.clashes.isEmpty, !control.isCancelled {
            appearance.cancel()
            guard let answer = await askAboutClashes(plan, window: progress.isVisible ? progress.window : window) else {
                var stopped = TransferResult()
                stopped.wasCancelled = true
                return stopped
            }
            choice = answer
            progress.show(beside: window)
        }
        let result = await FileTransfer.run(plan, clashes: choice, control: control)
        appearance.cancel()
        await report(kind == .copy ? "copied" : "moved", result.failures, window: window)
        return result
    }

    func trash(_ files: [URL], window: NSWindow?) async {
        await report("deleted", await FileChanges.trash(files), window: window)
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
        alert.informativeText = "Files that are replaced go to the Trash."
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
        return alert.runModal()
    }
}
