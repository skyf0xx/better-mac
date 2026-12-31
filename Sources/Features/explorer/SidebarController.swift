import AppKit
import DeskSystem

/// Favourites, common folders and drives. Every folder opens into a tree.
@MainActor
final class SidebarController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    private final class Node {
        let title: String
        /// Nil for a section heading.
        let url: URL?
        let isFavourite: Bool
        var children: [Node]
        var isLoaded = false

        init(_ title: String, url: URL? = nil, isFavourite: Bool = false, children: [Node] = []) {
            self.title = title
            self.url = url
            self.isFavourite = isFavourite
            self.children = children
        }
    }

    private let store: ExplorerStore
    private let choose: (URL) -> Void
    private let outline = NSOutlineView()
    private var sections: [Node] = []
    private var shown: URL?
    /// Set while the outline is changed by code, which it reports the same way as a click.
    private var isUpdating = false

    init(store: ExplorerStore, choose: @escaping (URL) -> Void) {
        self.store = store
        self.choose = choose
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SidebarController is created in code") }

    override func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("place"))
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.floatsGroupRows = false
        outline.dataSource = self
        outline.delegate = self
        outline.setAccessibilityLabel("Places")
        let menu = NSMenu()
        menu.delegate = self
        outline.menu = menu
        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        view = scroll
        reload()
    }

    /// Rebuilds the sections after favourites or drives change. Open folders in the tree close.
    func reload() {
        isUpdating = true
        let favourites = store.state.favourites.map { Node(Place($0).name, url: $0, isFavourite: true) }
        sections = [
            Node("Favourites", children: favourites),
            Node("Folders", children: Places.commonFolders().map { Node($0.name, url: $0.url) }),
            Node("Drives", children: Places.drives().map { Node($0.name, url: $0.url) }),
        ].filter { !$0.children.isEmpty }
        outline.reloadData()
        sections.forEach { outline.expandItem($0) }
        isUpdating = false
        if let shown { mark(shown) }
    }

    /// Highlights the folder the active pane shows, if it is visible in the sidebar.
    func mark(_ folder: URL) {
        shown = folder
        isUpdating = true
        let selected = outline.selectedRow
        let isMarked = selected >= 0 && url(at: selected)?.path == folder.path
        if !isMarked {
            if let row = (0..<outline.numberOfRows).first(where: { url(at: $0)?.path == folder.path }) {
                outline.selectRowIndexes([row], byExtendingSelection: false)
            } else {
                outline.deselectAll(nil)
            }
        }
        isUpdating = false
    }

    private func url(at row: Int) -> URL? { (outline.item(atRow: row) as? Node)?.url }

    // MARK: Outline

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Node)?.children.count ?? sections.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? Node)?.children[index] ?? sections[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let node = item as? Node else { return false }
        return node.url == nil || !node.isLoaded || !node.children.isEmpty
    }

    func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool { (item as? Node)?.url == nil }
    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool { (item as? Node)?.url != nil }
    func outlineView(_ outlineView: NSOutlineView, shouldShowOutlineCellForItem item: Any) -> Bool { (item as? Node)?.url != nil }
    func outlineView(_ outlineView: NSOutlineView, shouldCollapseItem item: Any) -> Bool { (item as? Node)?.url != nil }

    func outlineViewItemWillExpand(_ notification: Notification) {
        guard let node = notification.userInfo?["NSObject"] as? Node, let url = node.url, !node.isLoaded else { return }
        Task { [weak self] in
            // A folder that cannot be read simply has nothing to open here. The pane explains why.
            let found = (try? await FolderReader.read(url)) ?? []
            guard let self else { return }
            node.children = found.filter { $0.isFolder && !$0.isHidden }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                .map { Node($0.name, url: $0.url) }
            node.isLoaded = true
            isUpdating = true
            outline.reloadItem(node, reloadChildren: true)
            outline.expandItem(node)
            isUpdating = false
            if let shown { mark(shown) }
        }
    }

    /// The next opening reads the folder again.
    func outlineViewItemDidCollapse(_ notification: Notification) {
        (notification.userInfo?["NSObject"] as? Node)?.isLoaded = false
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isUpdating, let url = url(at: outline.selectedRow) else { return }
        choose(url)
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? Node else { return nil }
        let cell = NSTableCellView()
        let text = NSTextField(labelWithString: node.title)
        text.lineBreakMode = .byTruncatingTail
        cell.textField = text
        let row = NSStackView(views: [text])
        row.spacing = 6
        if let url = node.url {
            let image = NSImageView(image: NSWorkspace.shared.icon(forFile: url.path))
            image.widthAnchor.constraint(equalToConstant: 18).isActive = true
            image.heightAnchor.constraint(equalToConstant: 18).isActive = true
            cell.imageView = image
            row.insertArrangedSubview(image, at: 0)
        }
        row.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: cell.leadingAnchor),
            row.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor),
            row.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }
}

extension SidebarController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let node = outline.item(atRow: outline.clickedRow) as? Node, let url = node.url else { return }
        menu.addItem(ExplorerMenu.favouriteItem(url, store: store))
    }
}
