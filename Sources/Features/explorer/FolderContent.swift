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
    var back: () -> Void = {}
}

enum ExplorerFormat {
    static func date(_ date: Date?) -> String {
        date.map { "\($0.formatted(date: .numeric, time: .omitted)) \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
    }
}
