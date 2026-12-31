import AppKit
import DeskCore

/// Shows a folder as rows with columns.
@MainActor
final class FolderListView: NSObject, FolderContent, NSTableViewDataSource, NSTableViewDelegate {
    private static let columns: [(key: FolderSort.Key, title: String, width: CGFloat)] = [
        (.name, "Name", 380), (.modified, "Date modified", 150), (.kind, "Type", 190), (.size, "Size", 90),
    ]

    private let scroll = NSScrollView()
    private let table = Table()
    private let events: FolderContentEvents
    private var items: [FolderItem] = []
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
        table.style = .plain
        table.rowHeight = 30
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
        table.setAccessibilityLabel("Files")
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
    }

    var view: NSView { scroll }
    var keyView: NSView { table }
    var selectedPaths: Set<String> { Set(table.selectedRowIndexes.filter(items.indices.contains).map { items[$0].url.path }) }

    func show(_ items: [FolderItem], sort: FolderSort) {
        isUpdating = true
        self.items = items
        table.sortDescriptors = [NSSortDescriptor(key: sort.key.rawValue, ascending: sort.isAscending)]
        table.reloadData()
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

    func scrollToTop() { table.scrollRowToVisible(0) }

    @objc private func doubleClicked() {
        if table.clickedRow >= 0 { events.open() }
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn, let key = FolderSort.Key(rawValue: tableColumn.identifier.rawValue) else { return nil }
        let cell = tableView.makeView(withIdentifier: tableColumn.identifier, owner: nil) as? Cell
            ?? Cell(identifier: tableColumn.identifier, hasIcon: key == .name, isTrailing: key == .size)
        let item = items[row]
        cell.alphaValue = item.isHidden ? 0.5 : 1
        switch key {
        case .name:
            cell.textField?.stringValue = item.name
            cell.imageView?.image = ExplorerIcons.icon(for: item, side: 20)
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

    func tableViewSelectionDidChange(_ notification: Notification) {
        if !isUpdating { events.selectionChanged() }
    }

    private final class Cell: NSTableCellView {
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
                image.translatesAutoresizingMaskIntoConstraints = false
                addSubview(image)
                imageView = image
                NSLayoutConstraint.activate([
                    image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                    image.centerYAnchor.constraint(equalTo: centerYAnchor),
                    image.widthAnchor.constraint(equalToConstant: 20),
                    image.heightAnchor.constraint(equalToConstant: 20),
                ])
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

        override func keyDown(with event: NSEvent) {
            if event.isReturn { events.open() } else if event.isBackspace { events.back() } else { super.keyDown(with: event) }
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
            window?.makeFirstResponder(self)
            let row = row(at: convert(event.locationInWindow, from: nil))
            if row < 0 { deselectAll(nil) } else if !selectedRowIndexes.contains(row) {
                selectRowIndexes([row], byExtendingSelection: false)
            }
            return events.menu()
        }
    }
}

extension NSEvent {
    /// Return or the keypad's Enter, without Command, Option or Control.
    var isReturn: Bool {
        (keyCode == 36 || keyCode == 76) && modifierFlags.isDisjoint(with: [.command, .option, .control])
    }

    /// The Backspace key, which goes back as in Windows.
    var isBackspace: Bool {
        keyCode == 51 && modifierFlags.isDisjoint(with: [.command, .option, .control])
    }
}
