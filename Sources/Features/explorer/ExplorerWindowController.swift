import AppKit
import DeskCore
import DeskSystem

/// One window or tab: a sidebar and one or two panes.
@MainActor
final class ExplorerWindowController: NSWindowController, NSWindowDelegate {
    struct Events {
        var openTab: (URL, ExplorerWindowController) -> Void
        var openWindow: (URL) -> Void
        var closed: (ExplorerWindowController) -> Void
    }

    private let store: ExplorerStore
    private let pictures: FilePictures
    private let events: Events
    private let split = NSSplitViewController()
    private lazy var sidebar = SidebarController(store: store) { [weak self] in
        self?.activePane.go(to: $0)
    }
    private var panes: [PaneController] = []
    private var activeIndex = 0

    init(folder: URL, store: ExplorerStore, pictures: FilePictures, events: Events) {
        self.store = store
        self.pictures = pictures
        self.events = events
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true
        )
        window.tabbingIdentifier = "explorer"
        window.minSize = NSSize(width: 560, height: 320)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        panes = [makePane(folder: folder)]
        let side = NSSplitViewItem(sidebarWithViewController: sidebar)
        side.minimumThickness = 170
        side.maximumThickness = 360
        split.addSplitViewItem(side)
        split.addSplitViewItem(paneItem(activePane))
        window.contentViewController = split
        window.setContentSize(NSSize(width: 1080, height: 680))
        window.center()
        window.setFrameAutosaveName("explorer")
        window.delegate = self
        paneChanged(activePane)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ExplorerWindowController is created in code") }

    /// The pane the sidebar and menus act on.
    var activePane: PaneController { panes[activeIndex] }
    var isSplit: Bool { panes.count > 1 }

    /// Opens a second pane beside the first, or closes the inactive one.
    func toggleSplit() {
        if isSplit {
            let closing = panes.remove(at: 1 - activeIndex)
            activeIndex = 0
            if let item = split.splitViewItem(for: closing) { split.removeSplitViewItem(item) }
            showActive()
        } else {
            let pane = makePane(folder: activePane.folder, options: activePane.options)
            panes.append(pane)
            split.addSplitViewItem(paneItem(pane))
            balance()
            pane.takeKeyboard()
            return
        }
        activePane.takeKeyboard()
    }

    func placesChanged() { sidebar.reload() }

    func drivesChanged() {
        sidebar.reload()
        panes.forEach { $0.refresh() }
    }

    func openTab(_ folder: URL) { events.openTab(folder, self) }

    /// The plus button in the tab bar.
    override func newWindowForTab(_ sender: Any?) { openTab(activePane.folder) }

    func windowDidBecomeKey(_ notification: Notification) {
        store.remember(folder: activePane.folder, options: activePane.options)
    }

    func windowWillClose(_ notification: Notification) { events.closed(self) }

    private func makePane(folder: URL, options: FolderViewOptions? = nil) -> PaneController {
        PaneController(folder: folder, options: options ?? store.state.options, pictures: pictures, events: PaneController.Events(
            changed: { [weak self] in self?.paneChanged($0) },
            focused: { [weak self] in self?.paneFocused($0) },
            menu: { [weak self] pane in self.map { ExplorerMenu.contextMenu(for: pane, in: $0, store: $0.store, openWindow: $0.events.openWindow) } ?? NSMenu() }
        ))
    }

    private func paneItem(_ pane: PaneController) -> NSSplitViewItem {
        let item = NSSplitViewItem(viewController: pane)
        item.minimumThickness = 320
        return item
    }

    private func balance() {
        window?.layoutIfNeeded()
        let view = split.splitView
        guard view.arrangedSubviews.count == 3 else { return }
        let left = view.arrangedSubviews[0].frame.maxX
        view.setPosition(left + (view.bounds.width - left) / 2, ofDividerAt: 1)
    }

    private func paneFocused(_ pane: PaneController) {
        guard activePane !== pane, let index = panes.firstIndex(where: { $0 === pane }) else { return }
        activeIndex = index
        showActive()
        paneChanged(pane)
    }

    private func showActive() {
        panes.forEach { $0.isMarkedActive = isSplit && $0 === activePane }
    }

    private func paneChanged(_ pane: PaneController) {
        guard pane === activePane else { return }
        window?.title = FileManager.default.displayName(atPath: pane.folder.path)
        window?.representedURL = pane.folder
        sidebar.mark(pane.folder)
        store.remember(folder: pane.folder, options: pane.options)
    }
}
