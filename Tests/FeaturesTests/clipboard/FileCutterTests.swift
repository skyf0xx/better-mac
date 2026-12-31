import AppKit
import DeskRuntime
import Testing
@testable import DeskFeatures
@testable import DeskSystem

@MainActor
private final class Bench {
    let pasteboard = NSPasteboard.withUniqueName()
    var filesHaveKeyboard = true
    var posted: [CGKeyCode] = []
    private(set) lazy var cutter = FileCutter(
        clipboard: FileClipboard(clipboard: pasteboard, record: .withUniqueName()),
        filesHaveKeyboard: { [unowned self] in filesHaveKeyboard }
    ) { [unowned self] events in
        posted.append(CGKeyCode(events[0].getIntegerValueField(.keyboardEventKeycode)))
    }

    /// Returns true when the press was taken over.
    func press(_ key: CGKeyCode, repeating: Bool = false) -> Bool {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true)!
        event.flags = .maskCommand
        event.setIntegerValueField(.keyboardEventAutorepeat, value: repeating ? 1 : 0)
        if case .consume = cutter.handle(event) { return true }
        return false
    }

    func copy(_ object: NSPasteboardWriting = URL(filePath: "/tmp/a.txt") as NSURL) {
        pasteboard.clearContents()
        pasteboard.writeObjects([object])
    }
}

private let x: CGKeyCode = 7, c: CGKeyCode = 8, v: CGKeyCode = 9

@MainActor
struct FileCutterTests {
    private let bench = Bench()

    @Test func aCutMovesOnceThenPasteIsNormal() {
        #expect(bench.press(x))
        #expect(bench.posted == [c])
        bench.copy()
        #expect(bench.press(v))
        #expect(bench.posted == [c, v])
        #expect(!bench.press(v))
    }

    @Test func theCutIsRecordedBeforeThePaste() async throws {
        #expect(bench.press(x))
        bench.copy()
        try await Task.sleep(for: .milliseconds(200))
        bench.copy()
        #expect(!bench.press(v))
    }

    @Test func aHeldPasteDoesNotRepeat() {
        _ = bench.press(x)
        bench.copy()
        #expect(bench.press(v))
        #expect(bench.press(v, repeating: true))
        #expect(bench.posted == [c, v])
    }

    @Test func textKeepsItsOwnCutAndPaste() {
        bench.filesHaveKeyboard = false
        #expect(!bench.press(x))
        #expect(!bench.press(v))
        #expect(bench.posted.isEmpty)
    }

    @Test func pastingInTextKeepsTheCut() {
        _ = bench.press(x)
        bench.copy()
        bench.filesHaveKeyboard = false
        #expect(!bench.press(v))
        bench.filesHaveKeyboard = true
        #expect(bench.press(v))
    }

    @Test func copyingFilesAfterACutWithNothingSelectedDoesNotMoveThem() {
        _ = bench.press(x)
        #expect(!bench.press(c))
        bench.copy()
        #expect(!bench.press(v))
    }

    @Test func aPlainCopyIsNotACut() {
        #expect(!bench.press(c))
        bench.copy()
        #expect(!bench.press(v))
    }
}
