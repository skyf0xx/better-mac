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

    init(pictures: FilePictures, events: FolderContentEvents) {
        self.pictures = pictures
        self.events = events
        super.init()
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 112, height: 116)
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        grid.collectionViewLayout = layout
        grid.register(IconCell.self, forItemWithIdentifier: IconCell.identifier)
        grid.isSelectable = true
        grid.allowsMultipleSelection = true
        grid.backgroundColors = [.clear]
        grid.dataSource = self
        grid.delegate = self
        grid.events = events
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
        return cell
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) { events.selectionChanged() }
    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) { events.selectionChanged() }

    private final class Grid: NSCollectionView {
        private static let typingPause: TimeInterval = 1
        var events = FolderContentEvents()
        var find: (String) -> Void = { _ in }
        private var typed = ""
        private var lastTyped: TimeInterval = 0

        override func keyDown(with event: NSEvent) {
            if event.isReturn { return events.open() }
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
    private static let side: CGFloat = 64
    private var thumbnail: Task<Void, Never>?

    override func loadView() {
        let box = NSView()
        box.wantsLayer = true
        box.layer?.cornerRadius = 8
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
            image.topAnchor.constraint(equalTo: box.topAnchor, constant: 8),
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
        didSet { view.layer?.backgroundColor = isSelected ? NSColor.controlAccentColor.withAlphaComponent(0.3).cgColor : nil }
    }

    func show(_ item: FolderItem, pictures: FilePictures) {
        thumbnail?.cancel()
        textField?.stringValue = item.name
        view.alphaValue = item.isHidden ? 0.5 : 1
        view.setAccessibilityLabel(item.name)
        imageView?.image = pictures.icon(of: item.url)
        guard !item.isFolder else { return }
        thumbnail = Task { [weak self] in
            guard let picture = await pictures.thumbnail(of: item.url, modified: item.modified, side: Self.side),
                  !Task.isCancelled else { return }
            self?.imageView?.image = picture
        }
    }
}
