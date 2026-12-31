import AppKit
import DeskCore

/// One way of showing a folder's items.
@MainActor
protocol FolderContent: AnyObject {
    var view: NSView { get }
    /// The view that takes the keyboard.
    var keyView: NSView { get }
    var selectedPaths: Set<String> { get }

    func show(_ items: [FolderItem], sort: FolderSort)
    /// Selects the items and scrolls to the first.
    func select(_ paths: Set<String>)
    /// Selects the items without scrolling, after a live update.
    func restore(_ paths: Set<String>)
    func scrollToTop()
    /// During a search, says which folder below this one each item is in. Nil ends it.
    func showFolders(below folder: URL?)
    /// Fades the items that are about to move.
    func showCut(_ paths: Set<String>)
    /// Edits a name in place. Calls back with nil when the user gives up.
    func beginRename(_ item: FolderItem, done: @escaping (String?) -> Void)
}

/// What a content view reports to its pane.
@MainActor
struct FolderContentEvents {
    var open: () -> Void = {}
    var selectionChanged: () -> Void = {}
    var focused: () -> Void = {}
    var sort: (FolderSort) -> Void = { _ in }
    var menu: () -> NSMenu? = { nil }
    /// The middle mouse button on a folder.
    var openInNewTab: () -> Void = {}
    /// Returns true when the pane acted on the key.
    var key: (NSEvent) -> Bool = { _ in false }
    /// What dropping files would do, on a folder in the list or, with nil, on the shown folder.
    var dragOver: (any NSDraggingInfo, FolderItem?) -> NSDragOperation = { _, _ in [] }
    var drop: (any NSDraggingInfo, FolderItem?) -> Bool = { _, _ in false }
    var canDrag: () -> Bool = { true }
}

enum ExplorerFormat {
    static func date(_ date: Date?) -> String {
        date.map { "\($0.formatted(date: .numeric, time: .omitted)) \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
    }
}
