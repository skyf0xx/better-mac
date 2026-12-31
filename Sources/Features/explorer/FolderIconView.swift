import AppKit
import DeskCore
import DeskSystem

/// Shows a folder as a grid of icons and thumbnails.
@MainActor
final class FolderIconView: NSObject, FolderContent, NSCollectionViewDataSource, NSCollectionViewDelegate {
    private let scroll = NSScrollView()
    private let grid = Grid()
    private let pictures: FilePictures
    private let events: FolderContentEvents
    private var items: [FolderItem] = []
    private var cut: Set<String> = []
    /// The folder under a drag, or nil for the shown folder.
    private var target: FolderItem?

    init(pictures: FilePictures, events: FolderContentEvents) {
        self.pictures = pictures
        self.events = events
        super.init()
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 116, height: 138)
        layout.minimumInteritemSpacing = 4
        layout.minimumLineSpacing = 4
        layout.sectionInset = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        grid.collectionViewLayout = layout
        grid.register(IconCell.self, forItemWithIdentifier: IconCell.identifier)
        grid.isSelectable = true
        grid.allowsMultipleSelection = true
        grid.backgroundColors = [ExplorerTheme.content]
        grid.dataSource = self
        grid.delegate = self
        grid.events = events
        grid.registerForDraggedTypes(FileDrop.types)
        for isLocal in [true, false] { grid.setDraggingSourceOperationMask(FileDrop.offered, forLocal: isLocal) }
        grid.find = { [weak self] in self?.selectFirst(startingWith: $0) }
        grid.setAccessibilityLabel("Files")
        scroll.documentView = grid
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
    }

    var view: NSView { scroll }
    var keyView: NSView { grid }
    var selectedPaths: Set<String> { Set(grid.selectionIndexes.filter(items.indices.contains).map { items[$0].url.path }) }

    func show(_ items: [FolderItem], sort: FolderSort) {
        self.items = items
        grid.reloadData()
    }

    func select(_ paths: Set<String>) {
        restore(paths)
        guard let first = grid.selectionIndexPaths.min() else { return }
        grid.scrollToItems(at: [first], scrollPosition: .nearestHorizontalEdge)
    }

    func restore(_ paths: Set<String>) {
        let chosen = items.indices.filter { paths.contains(items[$0].url.path) }
        grid.selectionIndexPaths = Set(chosen.map { IndexPath(item: $0, section: 0) })
    }

    func scrollToTop() { grid.scroll(.zero) }

    func showCut(_ paths: Set<String>) {
        guard paths != cut else { return }
        cut = paths
        for path in grid.indexPathsForVisibleItems() { grid.item(at: path)?.view.alphaValue = alpha(items[path.item]) }
    }

    func beginRename(_ item: FolderItem, done: @escaping (String?) -> Void) {
        guard let index = items.firstIndex(where: { $0.url.path == item.url.path }) else { return done(nil) }
        let path = IndexPath(item: index, section: 0)
        grid.scrollToItems(at: [path], scrollPosition: .nearestHorizontalEdge)
        grid.layoutSubtreeIfNeeded()
        guard let cell = grid.item(at: path), let label = cell.textField else { return done(nil) }
        let name = item.url.lastPathComponent
        RenameField(name: name, stem: FileNames.stem(of: name, isFolder: item.isFolder), done: done).cover(label, in: cell.view)
    }

    private func alpha(_ item: FolderItem) -> CGFloat { item.isHidden || cut.contains(item.url.path) ? 0.5 : 1 }

    private func selectFirst(startingWith text: String) {
        guard let item = items.first(where: { $0.name.range(of: text, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil })
        else { return }
        select([item.url.path])
        events.selectionChanged()
    }

    // MARK: Grid

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let cell = collectionView.makeItem(withIdentifier: IconCell.identifier, for: indexPath)
        (cell as? IconCell)?.show(items[indexPath.item], pictures: pictures)
        cell.view.alphaValue = alpha(items[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) { events.selectionChanged() }
    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) { events.selectionChanged() }

    // MARK: Dragging

    func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> (any NSPasteboardWriting)? {
        items[indexPath.item].url as NSURL
    }

    func collectionView(
        _ collectionView: NSCollectionView, validateDrop info: any NSDraggingInfo,
        proposedIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
        dropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>
    ) -> NSDragOperation {
        target = nil
        if let path = grid.indexPathForItem(at: grid.convert(info.draggingLocation, from: nil)), items[path.item].isFolder {
            let operation = events.dragOver(info, items[path.item])
            if operation != [] {
                target = items[path.item]
                proposedIndexPath.pointee = path as NSIndexPath
                dropOperation.pointee = .on
                return operation
            }
        }
        return events.dragOver(info, nil)
    }

    func collectionView(
        _ collectionView: NSCollectionView, acceptDrop info: any NSDraggingInfo, indexPath: IndexPath, dropOperation: NSCollectionView.DropOperation
    ) -> Bool {
        events.drop(info, target)
    }

    private final class Grid: NSCollectionView {
        private static let typingPause: TimeInterval = 1
        var events = FolderContentEvents()
        var find: (String) -> Void = { _ in }
        private var typed = ""
        private var lastTyped: TimeInterval = 0

        override func keyDown(with event: NSEvent) {
            if events.key(event) { return }
            let text = event.characters ?? ""
            let isTyping = event.modifierFlags.isDisjoint(with: [.command, .option, .control])
                && !text.isEmpty && text.unicodeScalars.allSatisfy(CharacterSet.alphanumerics.union(.punctuationCharacters).contains)
            guard isTyping else { return super.keyDown(with: event) }
            typed = event.timestamp - lastTyped < Self.typingPause ? typed + text : text
            lastTyped = event.timestamp
            find(typed)
        }

        override func mouseDown(with event: NSEvent) {
            super.mouseDown(with: event)
            if event.clickCount == 2, indexPathForItem(at: convert(event.locationInWindow, from: nil)) != nil { events.open() }
        }

        override func otherMouseUp(with event: NSEvent) {
            guard event.buttonNumber == 2, let path = indexPathForItem(at: convert(event.locationInWindow, from: nil)) else {
                return super.otherMouseUp(with: event)
            }
            selectionIndexPaths = [path]
            events.openInNewTab()
        }

        override func becomeFirstResponder() -> Bool {
            events.focused()
            return super.becomeFirstResponder()
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            window?.makeFirstResponder(self)
            if let path = indexPathForItem(at: convert(event.locationInWindow, from: nil)) {
                if !selectionIndexPaths.contains(path) { selectionIndexPaths = [path] }
            } else {
                deselectAll(nil)
            }
            events.selectionChanged()
            return events.menu()
        }
    }
}

private final class IconCell: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("icon")
    private static let side: CGFloat = 88
    private var thumbnail: Task<Void, Never>?

    override func loadView() {
        let box = IconBox()
        let image = NSImageView()
        image.imageScaling = .scaleProportionallyUpOrDown
        let text = NSTextField(wrappingLabelWithString: "")
        text.alignment = .center
        text.maximumNumberOfLines = 2
        text.lineBreakMode = .byTruncatingMiddle
        text.cell?.truncatesLastVisibleLine = true
        text.font = .systemFont(ofSize: 12)
        text.isSelectable = false
        for part in [image, text] {
            part.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(part)
        }
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: box.topAnchor, constant: 6),
            image.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            image.widthAnchor.constraint(equalToConstant: Self.side),
            image.heightAnchor.constraint(equalToConstant: Self.side),
            text.topAnchor.constraint(equalTo: image.bottomAnchor, constant: 4),
            text.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 4),
            text.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -4),
        ])
        imageView = image
        textField = text
        view = box
    }

    override var isSelected: Bool {
        didSet { (view as? IconBox)?.isSelected = isSelected }
    }

    override var highlightState: NSCollectionViewItem.HighlightState {
        didSet { (view as? IconBox)?.isDropTarget = highlightState == .asDropTarget }
    }

    func show(_ item: FolderItem, pictures: FilePictures) {
        thumbnail?.cancel()
        textField?.stringValue = item.name
        view.setAccessibilityLabel(item.name)
        imageView?.image = ExplorerIcons.icon(for: item, side: Self.side)
        guard !item.isFolder else { return }
        thumbnail = Task { [weak self] in
            guard let picture = await pictures.thumbnail(of: item.url, modified: item.modified, side: Self.side),
                  !Task.isCancelled else { return }
            self?.imageView?.image = picture
        }
    }
}

/// The soft square behind a hovered or selected icon.
private final class IconBox: NSView {
    var isSelected = false {
        didSet { needsDisplay = true }
    }
    var isDropTarget = false {
        didSet { needsDisplay = true }
    }
    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected || isHovered || isDropTarget else { return }
        (isSelected || isDropTarget ? ExplorerTheme.selection : ExplorerTheme.hover).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
    }
}
