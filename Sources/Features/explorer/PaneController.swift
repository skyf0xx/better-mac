import AppKit
import Carbon.HIToolbox
import DeskCore
import DeskSystem
import SwiftUI

/// One independent browser: the files of a folder, or the Home or This Mac page.
@MainActor
final class PaneController: NSViewController {
    struct Events {
        /// The pane shows another location, or shows it differently.
        var changed: (PaneController) -> Void
        var focused: (PaneController) -> Void
        var openInNewTab: (ExplorerLocation) -> Void
        var menu: (PaneController) -> NSMenu
    }

    private static let recentLimit = 20

    private let events: Events
    private let store: ExplorerStore
    private let pictures: FilePictures
    private let notice = PaneNotice()
    private let holder = NSView()
    private let placeholder = PanePlaceholder()
    private let marker = NSBox()
    private let places = PlacesModel()
    private lazy var search = PaneSearch { [weak self] in self?.showResults() }
    private(set) var content: (any FolderContent)?
    private var shownView: NSView?
    private var allItems: [FolderItem] = []
    private var items: [FolderItem] = []
    private var watcher: FolderWatcher?
    /// The drives connected when the folder was opened, to tell a removed drive from a deleted folder.
    private var drives: [URL] = []
    private var loading: Task<Void, Never>?
    private var needsAnotherLoad = false
    /// What to select, and whether to rename it, once the folder has been read again.
    private var waiting: (paths: Set<String>, isRenaming: Bool)?
    /// A list that reloads would throw away the name being typed.
    private var isRenaming = false

    private(set) var history: BrowserHistory
    private(set) var options: FolderViewOptions
    private(set) var status = PaneStatus()

    init(location: ExplorerLocation, store: ExplorerStore, pictures: FilePictures, events: Events) {
        history = BrowserHistory(location)
        options = store.options(for: location)
        self.store = store
        self.pictures = pictures
        self.events = events
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneController is created in code") }

    var location: ExplorerLocation { history.current }
    var parentLocation: ExplorerLocation? { location.parent(drives: drives) }
    var breadcrumbs: [ExplorerLocation] { location.breadcrumbs(drives: drives) }
    var selectedItems: [FolderItem] {
        let paths = content?.selectedPaths ?? []
        return items.filter { paths.contains($0.url.path) }
    }

    /// Shows which half of a split view the bars act on.
    var isMarkedActive: Bool {
        get { !marker.isHidden }
        set { marker.isHidden = !newValue }
    }

    // MARK: Navigation

    func go(to location: ExplorerLocation, selecting child: URL? = nil) {
        history.visit(location)
        opened(selecting: child)
    }

    func goBack() {
        guard history.canGoBack else { return }
        let left = shownURL
        history.goBack()
        opened(selecting: left)
    }

    func goForward() {
        guard history.canGoForward else { return }
        history.goForward()
        opened(selecting: nil)
    }

    func goUp() {
        if let parent = parentLocation { go(to: parent, selecting: shownURL) }
    }

    /// Opens one folder in place, or every selected file in its default app.
    func openSelection() {
        let chosen = selectedItems
        if chosen.count == 1, let destination = destination(of: chosen[0]) { return go(to: destination) }
        for item in chosen where !item.isFolder {
            if location.archive == nil { open(file: item.url) } else { openFromArchive(item) }
        }
    }

    func open(file: URL) {
        Task {
            do {
                _ = try await NSWorkspace.shared.open(file, configuration: NSWorkspace.OpenConfiguration())
            } catch {
                if let window = view.window { _ = await NSAlert(error: error).beginSheetModal(for: window) }
            }
        }
    }

    func changeOptions(_ change: (inout FolderViewOptions) -> Void) {
        var changed = options
        change(&changed)
        guard changed != options else { return }
        store.setOptions(changed, for: location)
        apply(changed, takesKeyboard: true)
    }

    /// Shows the folder the way the store now has it.
    func reloadOptions() {
        let saved = store.options(for: location)
        if saved != options { apply(saved, takesKeyboard: hasKeyboard) }
    }

    private func apply(_ new: FolderViewOptions, takesKeyboard: Bool) {
        let old = options
        options = new
        if !location.isPage {
            let selection = content?.selectedPaths ?? []
            if options.mode != old.mode { showFolderView(takesKeyboard: takesKeyboard) }
            if options.showsHidden != old.showsHidden { searchAgain() }
            arrange(selecting: selection)
        }
        events.changed(self)
    }

    func takeKeyboard() {
        if let content, !location.isPage { view.window?.makeFirstResponder(content.keyView) }
    }

    private var hasKeyboard: Bool {
        guard let content, let holder = view.window?.firstResponder as? NSView else { return false }
        return holder.isDescendant(of: content.view)
    }

    /// Looks again, for example after a drive was removed.
    func refresh() {
        if location.isPage { showPlaces() } else { load(selecting: nil) }
    }

    /// The shown folder as an item of the folder above it.
    private var shownURL: URL? {
        location.folder ?? location.archive.map { $0.inside.isEmpty ? $0.file : $0.file.appending(path: $0.inside) }
    }

    // MARK: Search

    var searchText: String { search.text }

    /// Home and This Mac wait for Return, and then search the home folder.
    func search(for text: String) {
        // Leaving the search box reports the same text once more.
        if text != searchText { startSearch(text) }
    }

    private func startSearch(_ text: String) {
        search.start(text, below: location.folder, showsHidden: options.showsHidden)
        if location.isPage { events.changed(self) } else { showResults() }
    }

    func finishSearch() {
        let text = searchText
        if location.isPage, !text.isEmpty {
            go(to: .at(.homeDirectory))
            search(for: text)
        }
        takeKeyboard()
    }

    func searchAgain() {
        if search.isActive { startSearch(searchText) }
    }

    private func showResults() {
        arrange(selecting: content?.selectedPaths ?? [], keepsPosition: true)
        events.changed(self)
    }

    // MARK: View

    override func loadView() {
        marker.boxType = .custom
        marker.borderWidth = 0
        marker.fillColor = ExplorerTheme.accent
        marker.isHidden = true
        let stack = NSStackView(views: [notice, holder])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.alignment = .width
        holder.setContentHuggingPriority(.defaultLow, for: .vertical)
        let root = NSView()
        for part in [stack, marker] {
            part.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(part)
        }
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(placeholder)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            marker.topAnchor.constraint(equalTo: root.topAnchor),
            marker.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            marker.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            marker.heightAnchor.constraint(equalToConstant: 2),
            holder.widthAnchor.constraint(equalTo: stack.widthAnchor),
            notice.widthAnchor.constraint(equalTo: stack.widthAnchor),
            root.widthAnchor.constraint(greaterThanOrEqualToConstant: 280),
            placeholder.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            placeholder.topAnchor.constraint(equalTo: holder.topAnchor, constant: 70),
        ])
        view = root
        opened(selecting: nil)
    }

    func renameSelection() {
        guard let item = selectedItems.first, let content, !isRenaming else { return }
        isRenaming = true
        content.beginRename(item) { [weak self] name in
            guard let self else { return }
            isRenaming = false
            takeKeyboard()
            if let name { finishRename(item, to: name) }
            if needsAnotherLoad { load(selecting: nil) }
        }
    }

    func textSizeChanged() {
        content?.textSizeChanged()
        placeholder.textSizeChanged()
        notice.textSizeChanged()
    }

    func clipboardChanged() {
        content?.showCut(FileOperations.shared.cutPaths)
        if search.isActive {
            search.removeMissing()
            showResults()
        }
        events.changed(self)
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let hasCommand = event.modifierFlags.contains(.command)
        guard event.modifierFlags.isDisjoint(with: [.option, .control]) else { return false }
        switch (Int(event.keyCode), hasCommand) {
        case (kVK_Return, false), (kVK_ANSI_KeypadEnter, false): openSelection()
        case (kVK_Delete, false): goBack()
        case (kVK_Space, false): togglePreview()
        case (kVK_F2, false): perform(.rename)
        case (kVK_ForwardDelete, _), (kVK_Delete, true): perform(.delete)
        default: return false
        }
        return true
    }

    private func dropFolder(_ item: FolderItem?) -> URL? { item?.url ?? location.folder }

    /// Mouse side buttons, as in a browser.
    override func otherMouseDown(with event: NSEvent) {
        switch event.buttonNumber {
        case 3: goBack()
        case 4: goForward()
        default: super.otherMouseDown(with: event)
        }
    }

    private func show(_ next: NSView) {
        shownView?.removeFromSuperview()
        shownView = next
        next.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(next, positioned: .below, relativeTo: placeholder)
        NSLayoutConstraint.activate([
            next.topAnchor.constraint(equalTo: holder.topAnchor),
            next.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            next.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
            next.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
        ])
    }

    private func showFolderView(takesKeyboard: Bool = true) {
        let contentEvents = FolderContentEvents(
            open: { [weak self] in self?.openSelection() },
            selectionChanged: { [weak self] in self?.selectionChanged() },
            focused: { [weak self] in self.map { $0.events.focused($0) } },
            sort: { [weak self] sort in self?.changeOptions { $0.sort = sort } },
            menu: { [weak self] in self.map { $0.events.menu($0) } },
            openInNewTab: { [weak self] in
                guard let self else { return }
                selectedItems.compactMap(destination).forEach(events.openInNewTab)
            },
            key: { [weak self] in self?.handleKey($0) ?? false },
            dragOver: { [weak self] in FileDrop.operation($0, into: self?.dropFolder($1)) },
            drop: { [weak self] drag, item in
                guard let self, let folder = dropFolder(item) else { return false }
                return FileDrop.accept(drag, into: folder, window: view.window) { [weak self] in self?.reveal($0, in: folder) }
            },
            canDrag: { [weak self] in self?.location.archive == nil },
            rename: { [weak self] in self?.perform(.rename) }
        )
        let made: any FolderContent = switch options.mode {
        case .list: FolderListView(events: contentEvents)
        case .icons: FolderIconView(pictures: pictures, events: contentEvents)
        }
        content = made
        show(made.view)
        made.showCut(FileOperations.shared.cutPaths)
        if takesKeyboard { takeKeyboard() }
    }

    // MARK: Home and This Mac

    private func showPlaces() {
        content = nil
        allItems = []
        items = []
        places.isHome = location == .home
        places.chosen = nil
        if places.isHome {
            places.folders = store.quickAccess.map { folder in
                PlacesModel.Tile(
                    location: .at(folder), name: LocationNames.name(of: .at(folder)),
                    detail: LocationNames.name(of: .at(folder.deletingLastPathComponent()))
                )
            }
            loading = Task { [weak self] in
                let recent = await RecentFiles.load(limit: Self.recentLimit)
                guard !Task.isCancelled, let self else { return }
                loading = nil
                places.files = recent.map { PlacesModel.File(url: $0.url, used: $0.used) }
                showPlacesStatus()
            }
        } else {
            places.drives = Places.drives().map { drive in
                let space = Places.space(on: drive.url)
                let detail = space.map { "\(FileDetails.shortSize($0.free)) free of \(FileDetails.shortSize($0.total))" } ?? ""
                return PlacesModel.Tile(location: .at(drive.url), name: drive.name, detail: detail, usedShare: space?.usedShare, canEject: DriveEjector.canEject(drive.url))
            }
        }
        if !(shownView is NSHostingView<PlacesPage>) {
            let page = NSHostingView(rootView: PlacesPage(model: places, actions: PlacesPage.Actions(
                go: { [weak self] in self?.go(to: $0) }, open: { [weak self] in self?.open(file: $0) },
                openInNewTab: { [weak self] in self?.events.openInNewTab($0) },
                unpin: { [weak self] in self?.store.setPinned(false, $0) },
                eject: { [weak self] in DriveEject.run($0, window: self?.view.window) },
                focused: { [weak self] in self.map { $0.events.focused($0) } }
            )))
            page.sizingOptions = []
            show(page)
        }
        placeholder.isHidden = true
        showPlacesStatus()
    }

    private func showPlacesStatus() {
        status = PaneStatus(total: places.isHome ? places.folders.count + places.files.count : places.drives.count, selected: [])
        events.changed(self)
    }

    // MARK: Loading

    private func opened(selecting child: URL?) {
        notice.text = nil
        search.stop()
        loading?.cancel()
        loading = nil
        needsAnotherLoad = false
        waiting = nil
        drives = Places.mountedVolumes()
        let shownMode = options.mode
        options = store.options(for: location)
        guard !location.isPage, let watched = location.folder ?? location.archive?.file.deletingLastPathComponent() else {
            watcher = nil
            showPlaces()
            return
        }
        if content == nil {
            showFolderView()
        } else if options.mode != shownMode {
            showFolderView(takesKeyboard: hasKeyboard)
        }
        watcher = FolderWatcher(watched) { [weak self] in self?.load(selecting: nil) }
        events.changed(self)
        load(selecting: child.map { [$0.path] } ?? [])
    }

    /// - Parameter paths: what to select, or nil to keep the selection and scroll position.
    func load(selecting paths: Set<String>?, renaming: Bool = false) {
        guard let source = location.folder ?? location.archive?.file else { return }
        let archive = location.archive
        if let paths { waiting = (paths, renaming) }
        guard loading == nil, !isRenaming else {
            needsAnotherLoad = true
            return
        }
        needsAnotherLoad = false
        let wanted = waiting
        waiting = nil
        loading = Task { [weak self] in
            let result: Result<[FolderItem], FolderError>
            if let archive {
                guard let read = await self?.readArchive(archive) else { return }
                result = read
            } else {
                do throws(FolderError) { result = .success(try await FolderReader.read(source)) } catch { result = .failure(error) }
            }
            guard !Task.isCancelled, let self else { return }
            loading = nil
            guard !isRenaming else {
                if waiting == nil { waiting = wanted }
                needsAnotherLoad = true
                return
            }
            show(result, selecting: wanted?.paths, folder: source)
            if needsAnotherLoad { load(selecting: nil) }
            if wanted?.isRenaming == true { renameSelection() }
        }
    }

    private func show(_ result: Result<[FolderItem], FolderError>, selecting paths: Set<String>?, folder: URL) {
        switch result {
        case .success(let found):
            allItems = found
            arrange(selecting: paths ?? content?.selectedPaths ?? [], keepsPosition: paths == nil)
        case .failure(.missing): leaveMissing(folder)
        case .failure(let error):
            allItems = []
            arrange(selecting: [])
            placeholder.show(error, name: LocationNames.name(of: location))
        }
        events.changed(self)
    }

    private func leaveMissing(_ lost: URL) {
        let fallback = FolderFallback(
            missing: lost, drives: drives, connected: Places.mountedVolumes(), exists: FolderReader.exists
        )
        switch fallback {
        case .home(let drive):
            go(to: .at(.homeDirectory))
            notice.text = "“\(drive)” was disconnected, so you were moved to your home folder."
        case .parent(let parent):
            go(to: .at(parent))
            notice.text = "“\(lost.lastPathComponent)” no longer exists, so you were moved to “\(LocationNames.name(of: .at(parent)))”."
        }
    }

    private func arrange(selecting paths: Set<String>, keepsPosition: Bool = false) {
        items = options.arranged(search.results(from: allItems))
        content?.showFolders(below: search.isActive ? location.folder : nil)
        content?.show(items, sort: options.sort)
        if keepsPosition {
            content?.restore(paths)
        } else {
            content?.scrollToTop()
            content?.select(paths)
        }
        if !items.isEmpty { placeholder.isHidden = true } else if search.isActive { placeholder.showNoMatches(isSearching: search.isRunning) } else {
            placeholder.showEmpty()
        }
        updateStatus()
    }

    private func updateStatus() {
        status = PaneStatus(total: items.count, selected: selectedItems)
        if search.isRunning { status.count += "  Searching…" }
    }

    private func selectionChanged() {
        updateStatus()
        updatePreview()
        events.changed(self)
    }
}
