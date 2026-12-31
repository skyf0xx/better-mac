import CoreGraphics
import Testing
@testable import DeskCore

struct FileShortcutTests {
    @Test func readsCommandWithXCAndV() {
        #expect(FileShortcut(key: 7, flags: .maskCommand) == .cut)
        #expect(FileShortcut(key: 8, flags: .maskCommand) == .copy)
        #expect(FileShortcut(key: 9, flags: .maskCommand) == .paste)
        #expect(FileShortcut(key: 0, flags: .maskCommand) == nil)
    }

    @Test(arguments: [CGEventFlags.maskShift, .maskAlternate, .maskControl])
    func leavesOtherModifiersAlone(extra: CGEventFlags) {
        #expect(FileShortcut(key: 9, flags: [.maskCommand, extra]) == nil)
    }

    @Test func needsCommandAndIgnoresCapsLock() {
        #expect(FileShortcut(key: 7, flags: []) == nil)
        #expect(FileShortcut(key: 7, flags: [.maskCommand, .maskAlphaShift]) == .cut)
    }
}

struct PendingCutTests {
    private let cut = PendingCut(countBefore: 10)

    @Test func waitsUntilTheClipboardChanges() {
        #expect(cut.outcome(count: 10, holdsFiles: true) == .waiting)
    }

    @Test func isTakenByOneCopyOfFiles() {
        #expect(cut.outcome(count: 11, holdsFiles: true) == .taken)
    }

    @Test func isCancelledByAnythingElse() {
        #expect(cut.outcome(count: 11, holdsFiles: false) == .cancelled)
        #expect(cut.outcome(count: 12, holdsFiles: true) == .cancelled)
    }
}
