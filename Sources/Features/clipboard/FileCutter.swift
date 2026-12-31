import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Turns Command-X and Command-V on files into Finder's own Copy and Move Item Here.
@MainActor
final class FileCutter {
    private static let checkInterval = Duration.milliseconds(20)
    /// Finder copies in well under this. Later clipboard changes are someone else's.
    private static let checks = 100

    private let clipboard: FileClipboard
    private let filesHaveKeyboard: () -> Bool
    private let post: ([CGEvent]) -> Void

    private var pending: PendingCut?
    private var watch: Task<Void, Never>?
    private var heldKey: CGKeyCode?

    init(clipboard: FileClipboard, filesHaveKeyboard: @escaping () -> Bool, post: @escaping ([CGEvent]) -> Void) {
        self.clipboard = clipboard
        self.filesHaveKeyboard = filesHaveKeyboard
        self.post = post
    }

    func handle(_ event: CGEvent) -> EventDecision {
        let key = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        // A held key must not repeat a cut, or turn into a plain paste after the move.
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return key == heldKey ? .consume : .pass }
        heldKey = nil
        switch FileShortcut(key: key, flags: event.flags) {
        case .cut:
            forget()
            guard filesHaveKeyboard() else { return .pass }
            pending = PendingCut(countBefore: clipboard.changeCount)
            post(FinderFiles.copyKeys())
            startWatch()
        case .paste:
            settle()
            guard clipboard.isCut, filesHaveKeyboard() else { return .pass }
            clipboard.endCut()
            post(FinderFiles.moveKeys())
        case .copy:
            forget()
            return .pass
        case nil:
            return .pass
        }
        heldKey = key
        return .consume
    }

    /// Stops waiting for a cut that Finder has not copied yet.
    func forget() {
        watch?.cancel()
        watch = nil
        pending = nil
    }

    private func settle() {
        switch pending?.outcome(count: clipboard.changeCount, holdsFiles: clipboard.holdsFiles) {
        case .taken:
            clipboard.markCut()
            forget()
        case .cancelled:
            forget()
        case .waiting, nil:
            break
        }
    }

    private func startWatch() {
        watch = Task { [weak self] in
            for _ in 0..<Self.checks {
                try? await Task.sleep(for: Self.checkInterval)
                guard !Task.isCancelled, let self else { return }
                settle()
            }
            self?.forget()
        }
    }
}
