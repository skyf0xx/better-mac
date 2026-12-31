import AppKit
import DeskCore
import DeskSystem

/// The left side: Home, Quick access, This Mac with its drives as a tree, then the Recycle Bin.
@MainActor
final class NavigationPane: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    @MainActor
    private final class Node {
        /// Nil for the line between groups.
        let location: ExplorerLocation?
        let title: String
        let isPinned: Bool
        var isDrive = false
        var children: [Node] = []
        var isLoaded: Bool

        init(_ location: ExplorerLocation?, title: String? = nil, isPinned: Bool = false, isLoaded: Bool = false) {
            self.location = location
            self.title = title ?? location.map { LocationNames.name(of: $0) } ?? ""
            self.isPinned = isPinned
            self.isLoaded = isLoaded
        }
    }

    /// A pinned row being dragged to another place. Not a file drag, so nothing else accepts it.
    private static let pinnedRow = NSPasteboard.PasteboardType("local.macdesktop.quickaccess")
    /// Home and a line come before Quick access.
    private static let firstPinnedIndex = 2
    private let store: ExplorerStore
    private let choose: (ExplorerLocation) -> Void
    private let openInNewTab: (ExplorerLocation) -> Void
    private let outline = Outline()
    private var roots: [Node] = []
    private var shown: ExplorerLocation?
    /// Set while the outline is changed by code, which it reports the same way as a click.
    private var isUpdating = false

    init(store: ExplorerStore, choose: @escaping (ExplorerLocation) -> Void, openInNewTab: @escaping (ExplorerLocation) -> Void) {
        self.store = store
        self.choose = choose
        self.openInNewTab = openInNewTab
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("NavigationPane is created in code") }

    override func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("place"))
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .plain
        outline.indentationPerLevel = 14
        outline.intercellSpacing = .zero
        outline.backgroundColor = ExplorerTheme.bar
        outline.dataSource = self
        outline.delegate = self
        outline.setAccessibilityLabel("Navigation pane")
        outline.middleClick = { [weak self] row in self?.location(at: row).map { self?.openInNewTab($0) } }
        outline.registerForDraggedTypes(FileDrop.types + [Self.pinnedRow])
        outline.setDraggingSourceOperationMask(.move, forLocal: true)
        outline.setDraggingSourceOperationMask([], forLocal: false)
        let menu = NSMenu()
        menu.delegate = self
        outline.menu = menu
        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.contentInsets = NSEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        scroll.automaticallyAdjustsContentInsets = false
        scroll.backgroundColor = ExplorerTheme.bar
        view = scroll
        reload()
    }

    /// Rebuilds the pane after Quick access or the drives change. Open folders in the tree close.
    func reload() {
        isUpdating = true
        let mac = Node(.thisMac, isLoaded: true)
        mac.children = Places.drives().map {
            let node = Node(.at($0.url), title: $0.name)
            node.isDrive = true
            return node
        }
        let pinned = store.quickAccess.map { Node(.at($0), isPinned: true, isLoaded: true) }
        let bin = Node(.at(RecycleBin.folder), isLoaded: true)
        roots = [Node(.home, isLoaded: true), Node(nil, isLoaded: true)] + pinned
            + [Node(nil, isLoaded: true), mac, Node(nil, isLoaded: true), bin]
        outline.reloadData()
        outline.expandItem(mac)
        isUpdating = false
        if let shown { mark(shown) }
    }

    /// Draws the rows again. Open folders in the tree stay open.
    func textSizeChanged() {
        isUpdating = true
        outline.reloadData()
        isUpdating = false
        if let shown { mark(shown) }
    }

    /// Highlights what the active pane shows, if it is visible here.
    func mark(_ location: ExplorerLocation) {
        shown = location
        guard self.location(at: outline.selectedRow) != location else { return }
        isUpdating = true
        if let row = (0..<outline.numberOfRows).first(where: { self.location(at: $0) == location }) {
            outline.selectRowIndexes([row], byExtendingSelection: false)
        } else {
            outline.deselectAll(nil)
        }
        isUpdating = false
    }

    private func location(at row: Int) -> ExplorerLocation? { (outline.item(atRow: row) as? Node)?.location }

    // MARK: Outline

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Node)?.children.count ?? roots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? Node)?.children[index] ?? roots[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let node = item as? Node else { return false }
        return !node.isLoaded || !node.children.isEmpty
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool { (item as? Node)?.location != nil }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        (item as? Node)?.location == nil ? 13 : ExplorerText.row(30)
    }

    func outlineViewItemWillExpand(_ notification: Notification) {
        guard let node = notification.userInfo?["NSObject"] as? Node, let folder = node.location?.folder, !node.isLoaded else { return }
        Task { [weak self] in
            // A folder that cannot be read simply has nothing to open here. The pane explains why.
            let found = (try? await FolderReader.read(folder)) ?? []
            guard let self else { return }
            node.children = FolderSort().sorted(found.filter { $0.isFolder && !$0.isHidden }).map { Node(.at($0.url), title: $0.name) }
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
        guard let node = notification.userInfo?["NSObject"] as? Node, node.location?.folder != nil else { return }
        node.isLoaded = false
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isUpdating, let location = location(at: outline.selectedRow) else { return }
        choose(location)
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        guard (item as? Node)?.location != nil else { return NSTableRowView() }
        let row = SoftRowView()
        row.radius = 4
        row.inset = 4
        row.showsAccentBar = true
        return row
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? Node else { return nil }
        let cell = NSTableCellView()
        guard let location = node.location else {
            let line = NSBox()
            line.boxType = .separator
            pin(line, in: cell, trailing: -10)
            return cell
        }
        let text = NSTextField(labelWithString: node.title)
        text.font = ExplorerText.font
        text.lineBreakMode = .byTruncatingTail
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        text.setContentHuggingPriority(.init(1), for: .horizontal)
        cell.textField = text
        let icon = NSImageView(image: ExplorerIcons.icon(for: location, side: ExplorerText.icon(18)))
        // Image views take dropped pictures by default, which would keep files from reaching the place.
        icon.unregisterDraggedTypes()
        let row = NSStackView(views: [icon, text])
        row.distribution = .fill
        row.spacing = 8
        if node.isPinned {
            let glyph = NSImageView(image: NSImage(systemSymbolName: "pin", accessibilityDescription: "Pinned") ?? NSImage())
            glyph.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9, weight: .regular)
            glyph.contentTintColor = .tertiaryLabelColor
            row.addArrangedSubview(glyph)
        }
        if let drive = location.folder, node.isDrive, DriveEjector.canEject(drive) { row.addArrangedSubview(EjectButton(drive)) }
        pin(row, in: cell, trailing: -14)
        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> (any NSPasteboardWriting)? {
        guard let node = item as? Node, node.isPinned, let folder = node.location?.folder else { return nil }
        let writer = NSPasteboardItem()
        writer.setString(folder.path, forType: Self.pinnedRow)
        return writer
    }

    /// The gap between pinned rows nearest the pointer, or nil outside Quick access.
    private func pinnedGap(at point: NSPoint) -> Int? {
        let row = outline.row(at: point)
        guard row >= 0, let node = outline.item(atRow: row) as? Node, node.isPinned,
              let index = roots.firstIndex(where: { $0 === node }) else { return nil }
        return index - Self.firstPinnedIndex + (point.y > outline.rect(ofRow: row).midY ? 1 : 0)
    }

    func outlineView(
        _ outlineView: NSOutlineView, validateDrop info: any NSDraggingInfo, proposedItem item: Any?, proposedChildIndex index: Int
    ) -> NSDragOperation {
        if info.draggingPasteboard.string(forType: Self.pinnedRow) != nil {
            guard let gap = pinnedGap(at: outline.convert(info.draggingLocation, from: nil)) else { return [] }
            outlineView.setDropItem(nil, dropChildIndex: Self.firstPinnedIndex + gap)
            return .move
        }
        guard let node = item as? Node, let folder = node.location?.folder else { return [] }
        outlineView.setDropItem(node, dropChildIndex: NSOutlineViewDropOnItemIndex)
        return FileDrop.operation(info, into: folder)
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: any NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
        if let path = info.draggingPasteboard.string(forType: Self.pinnedRow) {
            store.movePinned(URL(filePath: path), to: index - Self.firstPinnedIndex)
            return true
        }
        return FileDrop.accept(info, into: (item as? Node)?.location?.folder, window: view.window)
    }

    private func pin(_ part: NSView, in cell: NSView, trailing: CGFloat) {
        part.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(part)
        NSLayoutConstraint.activate([
            part.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            part.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: trailing),
            part.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
    }

    private final class EjectButton: NSButton {
        private let drive: URL

        init(_ drive: URL) {
            self.drive = drive
            super.init(frame: .zero)
            image = NSImage(systemSymbolName: "eject.fill", accessibilityDescription: "Eject \(LocationNames.name(of: .at(drive)))")
            symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .regular)
            contentTintColor = .secondaryLabelColor
            isBordered = false
            toolTip = "Eject"
            target = self
            action = #selector(eject)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("EjectButton is created in code") }

        @objc private func eject() { DriveEject.run(drive, window: window) }
    }

    private final class Outline: NSOutlineView {
        var middleClick: (Int) -> Void = { _ in }

        /// Leaves room for the bar that marks the selected row.
        override func frameOfOutlineCell(atRow row: Int) -> NSRect { super.frameOfOutlineCell(atRow: row).offsetBy(dx: 5, dy: 0) }

        override func otherMouseUp(with event: NSEvent) {
            let row = row(at: convert(event.locationInWindow, from: nil))
            if event.buttonNumber == 2, row >= 0 { middleClick(row) } else { super.otherMouseUp(with: event) }
        }
    }
}

extension NavigationPane: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let location = location(at: outline.clickedRow) else { return menu.items = [] }
        menu.items = ExplorerMenu.placeItems(
            location, store: store, open: { [choose] in choose(location) }, openInNewTab: { [openInNewTab] in openInNewTab(location) }
        )
    }
}
