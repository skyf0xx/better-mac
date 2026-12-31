import AppKit

/// Finder's Get Info window.
@MainActor
public enum FileProperties {
    private static let service = "Finder/Show Info"
    private static let paths = NSPasteboard.PasteboardType("NSFilenamesPboardType")

    /// Returns false when Finder did not answer.
    public static func show(_ files: [URL]) -> Bool {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.declareTypes([paths], owner: nil)
        board.setPropertyList(files.map(\.path), forType: paths)
        return NSPerformService(service, board)
    }
}
