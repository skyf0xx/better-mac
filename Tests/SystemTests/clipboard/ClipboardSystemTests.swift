import AppKit
import Testing
@testable import DeskSystem

@MainActor
struct FileClipboardTests {
    private let clipboard = NSPasteboard.withUniqueName()
    private let record = NSPasteboard.withUniqueName()

    private func copy(_ object: NSPasteboardWriting) {
        clipboard.clearContents()
        clipboard.writeObjects([object])
    }

    @Test func aCutLastsUntilSomethingElseIsCopied() {
        let files = FileClipboard(clipboard: clipboard, record: record)
        copy(URL(filePath: "/tmp/a.txt") as NSURL)
        #expect(files.holdsFiles)
        #expect(!files.isCut)
        files.markCut()
        #expect(files.isCut)
        copy("text" as NSString)
        #expect(!files.isCut)
        #expect(!files.holdsFiles)
    }

    @Test func endingACutLeavesTheFilesOnTheClipboard() {
        let files = FileClipboard(clipboard: clipboard, record: record)
        copy(URL(filePath: "/tmp/a.txt") as NSURL)
        files.markCut()
        files.endCut()
        #expect(!files.isCut)
        #expect(files.holdsFiles)
    }

    @Test func anotherAppSeesTheSameCut() {
        copy(URL(filePath: "/tmp/a.txt") as NSURL)
        FileClipboard(clipboard: clipboard, record: record).markCut()
        #expect(FileClipboard(clipboard: clipboard, record: record).isCut)
    }
}

@MainActor
struct FinderFilesTests {
    @Test func sendsFindersOwnShortcuts() {
        let copy = FinderFiles.copyKeys(), move = FinderFiles.moveKeys()
        #expect(copy.map(\.type) == [.keyDown, .keyUp])
        #expect(copy.allSatisfy { $0.getIntegerValueField(.keyboardEventKeycode) == 8 && $0.flags.contains(.maskCommand) })
        #expect(move.map(\.type) == [.keyDown, .keyUp])
        #expect(move.allSatisfy {
            $0.getIntegerValueField(.keyboardEventKeycode) == 9 && $0.flags.contains([.maskCommand, .maskAlternate])
        })
    }
}
