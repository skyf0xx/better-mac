import AppKit
import DeskCore

/// Shows a folder as rows with columns.
@MainActor
final class FolderListView: NSObject, FolderContent, NSTableViewDataSource, NSTableViewDelegate {
    private static let columns: [(key: FolderSort.Key, title: String, width: CGFloat)] = [
        (.name, "Name", 380), (.modified, "Date modified", 170), (.kind, "Type", 190), (.size, "Size", 90),
    ]

    private static let folderColumn = NSUserInterfaceItemIdentifier("folder")

    private let scroll = NSScrollView()
    private let table = Table()
    private let events: FolderContentEvents
    private var items: [FolderItem] = []
    private var cut: Set<String> = []
    /// The searched folder, while the extra column is shown.
    private var searched: URL?
    /// The text size the column widths fit.
    private var fitted = ExplorerTextSize.small
    /// Set while the table is changed by code, which it reports the same way as a click.
    private var isUpdating = false

    init(events: FolderContentEvents) {
        self.events = events
        super.init()
        for column in Self.columns {
            let added = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.key.rawValue))
            added.title = column.title
            added.width = column.width
            added.minWidth = column.key == .name ? 180 : 60
            let startsAscending = column.key == .name || column.key == .kind
            added.sortDescriptorPrototype = NSSortDescriptor(key: column.key.rawValue, ascending: startsAscending)
            if column.key == .size { added.headerCell.alignment = .right }
            table.addTableColumn(added)
        }
        table.headerView = ColumnHeaderView(frame: table.headerView?.frame ?? .zero)
        table.style = .plain
        table.intercellSpacing = NSSize(width: 12, height: 0)
        table.backgroundColor = ExplorerTheme.content
        table.allowsMultipleSelection = true
        table.allowsColumnReordering = false
        table.columnAutoresizingStyle = .noColumnAutoresizing
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(doubleClicked)
        table.events = events
        table.registerForDraggedTypes(FileDrop.types)
        for isLocal in [true, false] { table.setDraggingSourceOperationMask(FileDrop.offered, forLocal: isLocal) }
        table.setAccessibilityLabel("Files")
        fit()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
    }

    /// Makes the rows and columns fit the chosen text size.
    private func fit() {
        let size = ExplorerText.shared.size
        for column in table.tableColumns { column.width *= size.rawValue / fitted.rawValue }
        fitted = size
        table.rowHeight = ExplorerText.row(30)
    }

    func textSizeChanged() {
        let selected = selectedPaths
        fit()
        table.reloadData()
        restore(selected)
    }

    var view: NSView { scroll }
    var keyView: NSView { table }
    var selectedPaths: Set<String> { Set(table.selectedRowIndexes.filter(items.indices.contains).map { items[$0].url.path }) }

    func show(_ items: [FolderItem], sort: FolderSort) {
        isUpdating = true
        let isSame = items == self.items
        self.items = items
        table.sortDescriptors = [NSSortDescriptor(key: sort.key.rawValue, ascending: sort.isAscending)]
        // Rebuilding the rows between two clicks would lose the double click.
        if !isSame {
            table.slowClick.cancel()
            table.reloadData()
        }
        isUpdating = false
    }

    func select(_ paths: Set<String>) {
        restore(paths)
        table.selectedRowIndexes.first.map(table.scrollRowToVisible)
    }

    func restore(_ paths: Set<String>) {
        isUpdating = true
        let rows = IndexSet(items.indices.filter { paths.contains(items[$0].url.path) })
        table.selectRowIndexes(rows, byExtendingSelection: false)
        isUpdating = false
    }

    func showFolders(below folder: URL?) {
        searched = folder
        let shown = table.tableColumn(withIdentifier: Self.folderColumn)
        if folder != nil, shown == nil {
            let column = NSTableColumn(identifier: Self.folderColumn)
            column.title = "Folder"
            column.width = 240 * fitted.rawValue / ExplorerTextSize.small.rawValue
            table.addTableColumn(column)
            table.moveColumn(table.numberOfColumns - 1, toColumn: 1)
        } else if folder == nil, let shown {
            table.removeTableColumn(shown)
        }
    }

    /// The item's folder, starting below the searched one.
    private func folder(of item: FolderItem) -> String {
        guard let searched else { return "" }
        let base = searched.path == "/" ? "/" : searched.path + "/"
        let path = item.url.deletingLastPathComponent().path
        return path.hasPrefix(base) ? String(path.dropFirst(base.count)) : ""
    }

    func scrollToTop() { table.scrollRowToVisible(0) }

    func showCut(_ paths: Set<String>) {
        guard paths != cut else { return }
        cut = paths
        table.enumerateAvailableRowViews { _, row in
            for column in 0..<table.numberOfColumns { table.view(atColumn: column, row: row, makeIfNecessary: false)?.alphaValue = alpha(row) }
        }
    }

    func beginRename(_ item: FolderItem, done: @escaping (String?) -> Void) {
        guard let row = items.firstIndex(where: { $0.url.path == item.url.path }) else { return done(nil) }
        table.scrollRowToVisible(row)
        guard let cell = table.view(atColumn: 0, row: row, makeIfNecessary: true) as? Cell, let label = cell.textField else { return done(nil) }
        let name = item.url.lastPathComponent
        RenameField(name: name, stem: FileNames.stem(of: name, isFolder: item.isFolder), done: done).cover(label, in: cell)
    }

    private func alpha(_ row: Int) -> CGFloat {
        items.indices.contains(row) && (items[row].isHidden || cut.contains(items[row].url.path)) ? 0.5 : 1
    }

    @objc private func doubleClicked() {
        if table.clickedRow >= 0 { events.open() }
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if let tableColumn, tableColumn.identifier == Self.folderColumn {
            let cell = tableView.makeView(withIdentifier: Self.folderColumn, owner: nil) as? Cell
                ?? Cell(identifier: Self.folderColumn, hasIcon: false, isTrailing: false)
            cell.textField?.stringValue = folder(of: items[row])
            cell.applyTextSize()
            cell.toolTip = items[row].url.deletingLastPathComponent().path
            return cell
        }
        guard let tableColumn, let key = FolderSort.Key(rawValue: tableColumn.identifier.rawValue) else { return nil }
        let cell = tableView.makeView(withIdentifier: tableColumn.identifier, owner: nil) as? Cell
            ?? Cell(identifier: tableColumn.identifier, hasIcon: key == .name, isTrailing: key == .size)
        let item = items[row]
        cell.alphaValue = alpha(row)
        cell.applyTextSize()
        switch key {
        case .name:
            cell.textField?.stringValue = item.name
            cell.imageView?.image = ExplorerIcons.icon(for: item, side: ExplorerText.icon(20))
        case .modified: cell.textField?.stringValue = ExplorerFormat.date(item.modified)
        case .kind: cell.textField?.stringValue = item.kind
        case .size: cell.textField?.stringValue = item.size.map(FileDetails.columnSize) ?? ""
        }
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let identifier = NSUserInterfaceItemIdentifier("row")
        if let known = tableView.makeView(withIdentifier: identifier, owner: nil) as? SoftRowView { return known }
        let made = SoftRowView()
        made.identifier = identifier
        made.radius = 4
        made.inset = 4
        return made
    }

    func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int) -> String? {
        tableColumn?.identifier.rawValue == FolderSort.Key.name.rawValue ? items[row].name : nil
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard !isUpdating, let chosen = tableView.sortDescriptors.first,
              let key = chosen.key.flatMap(FolderSort.Key.init) else { return }
        events.sort(FolderSort(key, isAscending: chosen.ascending))
    }

    // MARK: Dragging

    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession, willBeginAt screenPoint: NSPoint, forRowIndexes rowIndexes: IndexSet) {
        table.slowClick.cancel()
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        events.canDrag() ? items[row].url as NSURL : nil
    }

    func tableView(
        _ tableView: NSTableView, validateDrop info: any NSDraggingInfo, proposedRow row: Int, proposedDropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
        let row = tableView.row(at: tableView.convert(info.draggingLocation, from: nil))
        if items.indices.contains(row), items[row].isFolder {
            let operation = events.dragOver(info, items[row])
            if operation != [] {
                tableView.setDropRow(row, dropOperation: .on)
                return operation
            }
        }
        tableView.setDropRow(-1, dropOperation: .on)
        return events.dragOver(info, nil)
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: any NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        events.drop(info, items.indices.contains(row) ? items[row] : nil)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        if !isUpdating { events.selectionChanged() }
    }

    private final class Cell: NSTableCellView {
        private var iconSize: [NSLayoutConstraint] = []

        func applyTextSize() {
            textField?.font = ExplorerText.font
            iconSize.forEach { $0.constant = ExplorerText.icon(20) }
        }

        init(identifier: NSUserInterfaceItemIdentifier, hasIcon: Bool, isTrailing: Bool) {
            super.init(frame: .zero)
            self.identifier = identifier
            let text = NSTextField(labelWithString: "")
            text.lineBreakMode = .byTruncatingMiddle
            text.alignment = isTrailing ? .right : .natural
            if !hasIcon { text.textColor = .secondaryLabelColor }
            text.translatesAutoresizingMaskIntoConstraints = false
            addSubview(text)
            textField = text
            var leading = leadingAnchor
            if hasIcon {
                let image = NSImageView()
                // Image views take dropped pictures by default, which would keep files from reaching the folder.
                image.unregisterDraggedTypes()
                image.translatesAutoresizingMaskIntoConstraints = false
                addSubview(image)
                imageView = image
                NSLayoutConstraint.activate([
                    image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                    image.centerYAnchor.constraint(equalTo: centerYAnchor),
                ])
                iconSize = [image.widthAnchor.constraint(equalToConstant: 20), image.heightAnchor.constraint(equalToConstant: 20)]
                NSLayoutConstraint.activate(iconSize)
                leading = image.trailingAnchor
            }
            NSLayoutConstraint.activate([
                text.leadingAnchor.constraint(equalTo: leading, constant: hasIcon ? 6 : 0),
                text.trailingAnchor.constraint(equalTo: trailingAnchor),
                text.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Cell is created in code") }
    }

    private final class Table: NSTableView {
        var events = FolderContentEvents()
        let slowClick = SlowClick()

        override func mouseDown(with event: NSEvent) {
            slowClick.cancel()
            let row = row(at: convert(event.locationInWindow, from: nil))
            if row >= 0, selectedRowIndexes == [row], isOnName(event, row: row) {
                slowClick.press(event, in: self, isStillSelected: { [weak self] in self?.selectedRowIndexes == [row] }, rename: events.rename)
            }
            super.mouseDown(with: event)
        }

        /// The name's own text, not the rest of its wide column.
        private func isOnName(_ event: NSEvent, row: Int) -> Bool {
            let column = column(withIdentifier: NSUserInterfaceItemIdentifier(FolderSort.Key.name.rawValue))
            guard column >= 0, let label = (view(atColumn: column, row: row, makeIfNecessary: false) as? NSTableCellView)?.textField
            else { return false }
            var text = label.bounds
            text.size.width = min(text.width, label.intrinsicContentSize.width)
            return text.contains(label.convert(event.locationInWindow, from: nil))
        }

        override func keyDown(with event: NSEvent) {
            slowClick.cancel()
            if !events.key(event) { super.keyDown(with: event) }
        }

        override func becomeFirstResponder() -> Bool {
            events.focused()
            return super.becomeFirstResponder()
        }

        override func otherMouseUp(with event: NSEvent) {
            let row = row(at: convert(event.locationInWindow, from: nil))
            guard event.buttonNumber == 2, row >= 0 else { return super.otherMouseUp(with: event) }
            selectRowIndexes([row], byExtendingSelection: false)
            events.openInNewTab()
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            slowClick.cancel()
            window?.makeFirstResponder(self)
            let row = row(at: convert(event.locationInWindow, from: nil))
            if row < 0 { deselectAll(nil) } else if !selectedRowIndexes.contains(row) {
                selectRowIndexes([row], byExtendingSelection: false)
            }
            return events.menu()
        }
    }
}
