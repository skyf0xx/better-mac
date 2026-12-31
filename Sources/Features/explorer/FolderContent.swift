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
    func textSizeChanged()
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
    /// A slow second click on the name of the selected item.
    var rename: () -> Void = {}
}

/// Renames after a click on the name of the item that was already selected, as in Windows. It waits out the double-click
/// time first, because a double click opens the item.
@MainActor
final class SlowClick {
    private var waiting: Task<Void, Never>?
    private weak var keyWindow: NSWindow?
    /// When the window took the keyboard, on the same clock as events.
    private var keySince: TimeInterval = 0
    private var observer: (any NSObjectProtocol)?

    init() {
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated {
                self?.keyWindow = window
                self?.keySince = ProcessInfo.processInfo.systemUptime
            }
        }
    }

    isolated deinit {
        observer.map(NotificationCenter.default.removeObserver)
        waiting?.cancel()
    }

    /// Call for a press on the name of the only selected item. `view` is the list that shows it.
    func press(_ event: NSEvent, in view: NSView, isStillSelected: @escaping () -> Bool, rename: @escaping () -> Void) {
        cancel()
        guard let window = view.window, window.isKeyWindow, window.firstResponder === view, event.clickCount == 1,
              event.modifierFlags.isDisjoint(with: [.command, .shift, .control, .option]) else { return }
        // The click that brings the window forward only does that.
        guard window !== keyWindow || event.timestamp > keySince else { return }
        waiting = Task { [weak view] in
            try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
            guard !Task.isCancelled, NSEvent.pressedMouseButtons == 0, let view, let window = view.window,
                  window.isKeyWindow, window.firstResponder === view, isStillSelected() else { return }
            rename()
        }
    }

    func cancel() {
        waiting?.cancel()
        waiting = nil
    }
}

enum ExplorerFormat {
    /// Today and yesterday are named; an older day keeps its date.
    static func date(_ date: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let date else { return "" }
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return "Today at \(time)" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday at \(time)"
        }
        return "\(date.formatted(date: .numeric, time: .omitted)) \(time)"
    }
}
