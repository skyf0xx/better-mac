import AppKit
import Testing
@testable import DeskFeatures

@MainActor
struct FileCommandTests {
    @Test func nothingIsOfferedOutsideFolders() {
        #expect(FileCommand.available(in: false, isWritable: true, selected: 2, holdsFiles: true).isEmpty)
    }

    @Test func aReadOnlyFolderOnlyAllowsCopying() {
        #expect(FileCommand.available(in: true, isWritable: false, selected: 1, holdsFiles: true) == [.copy, .copyPath, .properties])
    }

    @Test func theSelectionAndClipboardDecideTheRest() {
        let none = FileCommand.available(in: true, isWritable: true, selected: 0, holdsFiles: true)
        #expect(none == [.newFolder, .newTextDocument, .paste, .copyPath, .properties])
        #expect(FileCommand.available(in: true, isWritable: true, selected: 1, holdsFiles: false).isSuperset(of: [.cut, .copy, .rename, .delete]))
        #expect(!FileCommand.available(in: true, isWritable: true, selected: 2, holdsFiles: true).contains(.rename))
    }
}

@MainActor
struct RenameFieldTests {
    @Test func reportsOnceEvenWhenEditingEndsTwice() {
        var names: [String?] = []
        let field = RenameField(name: "a.txt", stem: "a") { names.append($0) }
        field.stringValue = "b.txt"
        field.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
        field.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
        #expect(names == ["b.txt"])
    }
}
