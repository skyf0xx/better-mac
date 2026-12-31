import AppKit

/// The system clipboard, with a record of whether its files were cut.
///
/// The record is a second pasteboard holding the clipboard's change count, so every app in this product sees the same
/// cut and any later copy, from any app, ends it.
@MainActor
public final class FileClipboard {
    private static let countType = NSPasteboard.PasteboardType("com.macdesktop.cut-change-count")

    private let clipboard: NSPasteboard
    private let record: NSPasteboard

    public convenience init() {
        self.init(clipboard: .general, record: NSPasteboard(name: NSPasteboard.Name("com.macdesktop.cut")))
    }

    init(clipboard: NSPasteboard, record: NSPasteboard) {
        self.clipboard = clipboard
        self.record = record
    }

    public var changeCount: Int { clipboard.changeCount }

    public var holdsFiles: Bool { clipboard.types?.contains(.fileURL) == true }

    /// True while the clipboard still holds the files that were cut.
    public var isCut: Bool {
        guard let count = record.string(forType: Self.countType).flatMap(Int.init) else { return false }
        return count == clipboard.changeCount
    }

    /// Records the clipboard's present files as cut.
    public func markCut() {
        record.clearContents()
        record.setString(String(clipboard.changeCount), forType: Self.countType)
    }

    public func endCut() {
        record.clearContents()
    }

    public var files: [URL] {
        clipboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    public func write(_ files: [URL], isCut: Bool) {
        clipboard.clearContents()
        clipboard.writeObjects(files as [NSURL])
        if isCut { markCut() } else { endCut() }
    }

    public func write(_ text: String) {
        clipboard.clearContents()
        clipboard.setString(text, forType: .string)
        endCut()
    }

    /// Empties the clipboard after its cut files moved away, unless something else was copied since.
    public func finishCut(changeCount: Int) {
        guard clipboard.changeCount == changeCount else { return }
        clipboard.clearContents()
        endCut()
    }
}
