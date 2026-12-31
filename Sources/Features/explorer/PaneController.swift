import AppKit
import DeskCore
import DeskSystem

/// One independent folder browser: a header, the files and a status line.
@MainActor
final class PaneController: NSViewController {
    struct Events {
        /// The pane shows another folder or changed how it shows it.
        var changed: (PaneController) -> Void
        var focused: (PaneController) -> Void
        var menu: (PaneController) -> NSMenu
    }

    private let events: Events
    private let pictures: FilePictures
    private let notice = PaneNotice()
    private let holder = NSView()
    private let placeholder = PanePlaceholder()
    private let status = NSTextField(labelWithString: "")
    private lazy var header = PaneHeader(actions: PaneHeader.Actions(
        back: { [weak self] in self?.goBack() }, forward: { [weak self] in self?.goForward() },
        up: { [weak self] in self?.goUp() }, go: { [weak self] in self?.go(to: $0) },
        setMode: { [weak self] mode in self?.changeOptions { $0.mode = mode } }
    ))
    private var content: (any FolderContent)?
    private var history: BrowserHistory
    private(set) var options: FolderViewOptions
    private var allItems: [FolderItem] = []
    private var items: [FolderItem] = []
    private var watcher: FolderWatcher?
    /// The drives connected when the folder was opened, to tell a removed drive from a deleted folder.
    private var drives: [URL] = []
    private var loading: Task<Void, Never>?
    private var needsAnotherLoad = false

    init(folder: URL, options: FolderViewOptions, pictures: FilePictures, events: Events) {
        history = BrowserHistory(folder)
        self.options = options
        self.pictures = pictures
        self.events = events
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneController is created in code") }

    var folder: URL { history.current }
    var selectedItems: [FolderItem] {
        let paths = content?.selectedPaths ?? []
        return items.filter { paths.contains($0.url.path) }
    }

    var isMarkedActive: Bool {
        get { header.showsMarker }
        set { header.showsMarker = newValue }
    }

    // MARK: Navigation

    func go(to folder: URL, selecting child: URL? = nil) {
        history.visit(folder)
        opened(selecting: child)
    }

    func goBack() {
        let left = folder
        history.goBack()
        opened(selecting: left)
    }

    func goForward() {
        history.goForward()
        opened(selecting: nil)
    }

    func goUp() {
        guard let parent = FolderPath.parent(of: folder, drives: drives) else { return }
        go(to: parent, selecting: folder)
    }

    /// Opens one folder in place, or every selected file in its default app.
    func openSelection() {
        let chosen = selectedItems
        if chosen.count == 1, chosen[0].isFolder { return go(to: chosen[0].url) }
        for item in chosen where !item.isFolder {
            Task {
                do {
                    _ = try await NSWorkspace.shared.open(item.url, configuration: NSWorkspace.OpenConfiguration())
                } catch {
                    let alert = NSAlert(error: error)
                    if let window = view.window { _ = await alert.beginSheetModal(for: window) }
                }
            }
        }
    }

    func changeOptions(_ change: (inout FolderViewOptions) -> Void) {
        let old = options
        change(&options)
        guard options != old else { return }
        let selection = content?.selectedPaths ?? []
        if options.mode != old.mode { installContent() }
        arrange(selecting: selection)
        showHeader()
        events.changed(self)
    }

    func select(_ child: URL) { content?.select([child.path]) }

    func takeKeyboard() {
        if let content { view.window?.makeFirstResponder(content.keyView) }
    }

    /// Looks at the folder again, for example after a drive was removed.
    func refresh() { load(selecting: nil) }

    // MARK: View

    override func loadView() {
        status.font = .systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingTail
        status.setContentHuggingPriority(.init(1), for: .horizontal)
        let footer = NSStackView(views: [status])
        footer.edgeInsets = NSEdgeInsets(top: 4, left: 14, bottom: 5, right: 14)
        let stack = NSStackView(views: [header, notice, holder, footer])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.alignment = .width
        holder.setContentHuggingPriority(.defaultLow, for: .vertical)
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(placeholder)
        let root = NSView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.safeAreaLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            root.widthAnchor.constraint(greaterThanOrEqualToConstant: 320),
            placeholder.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
        ])
        view = root
        installContent()
        opened(selecting: nil)
    }

    /// Mouse side buttons, as in a browser.
    override func otherMouseDown(with event: NSEvent) {
        switch event.buttonNumber {
        case 3: goBack()
        case 4: goForward()
        default: super.otherMouseDown(with: event)
        }
    }

    private func installContent() {
        let hadKeyboard = content.map { view.window?.firstResponder === $0.keyView } ?? false
        content?.view.removeFromSuperview()
        let contentEvents = FolderContentEvents(
            open: { [weak self] in self?.openSelection() },
            selectionChanged: { [weak self] in self?.showStatus() },
            focused: { [weak self] in self.map { $0.events.focused($0) } },
            sort: { [weak self] sort in self?.changeOptions { $0.sort = sort } },
            menu: { [weak self] in self.map { $0.events.menu($0) } }
        )
        let made: any FolderContent = switch options.mode {
        case .list: FolderListView(pictures: pictures, events: contentEvents)
        case .icons: FolderIconView(pictures: pictures, events: contentEvents)
        }
        content = made
        made.view.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(made.view, positioned: .below, relativeTo: placeholder)
        NSLayoutConstraint.activate([
            made.view.topAnchor.constraint(equalTo: holder.topAnchor),
            made.view.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            made.view.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
            made.view.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
        ])
        if hadKeyboard { takeKeyboard() }
    }

    // MARK: Loading

    private func opened(selecting child: URL?) {
        notice.text = nil
        drives = Places.mountedVolumes()
        watcher = FolderWatcher(folder) { [weak self] in self?.load(selecting: nil) }
        showHeader()
        events.changed(self)
        loading?.cancel()
        loading = nil
        load(selecting: child.map { [$0.path] } ?? [])
    }

    /// - Parameter paths: what to select, or nil to keep the selection and scroll position.
    private func load(selecting paths: Set<String>?) {
        guard loading == nil else {
            needsAnotherLoad = true
            return
        }
        needsAnotherLoad = false
        let folder = folder
        loading = Task { [weak self] in
            let result: Result<[FolderItem], FolderError>
            do throws(FolderError) { result = .success(try await FolderReader.read(folder)) } catch { result = .failure(error) }
            guard !Task.isCancelled, let self else { return }
            loading = nil
            show(result, selecting: paths)
            if needsAnotherLoad { load(selecting: nil) }
        }
    }

    private func show(_ result: Result<[FolderItem], FolderError>, selecting paths: Set<String>?) {
        switch result {
        case .success(let found):
            allItems = found
            arrange(selecting: paths ?? content?.selectedPaths ?? [], keepsPosition: paths == nil)
        case .failure(.missing): leaveMissingFolder()
        case .failure(let error):
            allItems = []
            arrange(selecting: [])
            placeholder.show(error, name: name(of: folder))
            status.stringValue = ""
        }
    }

    private func leaveMissingFolder() {
        let lost = folder
        let fallback = FolderFallback(
            missing: lost, drives: drives, connected: Places.mountedVolumes(), exists: FolderReader.exists
        )
        switch fallback {
        case .home(let drive):
            go(to: .homeDirectory)
            notice.text = "“\(drive)” was disconnected, so this pane moved to your home folder."
        case .parent(let parent):
            go(to: parent)
            notice.text = "“\(lost.lastPathComponent)” no longer exists, so this pane moved to “\(name(of: parent))”."
        }
    }

    private func arrange(selecting paths: Set<String>, keepsPosition: Bool = false) {
        items = options.arranged(allItems)
        content?.show(items, sort: options.sort)
        if !keepsPosition { content?.scrollToTop() }
        if keepsPosition { content?.restore(paths) } else { content?.select(paths) }
        if items.isEmpty { placeholder.showEmpty() } else { placeholder.isHidden = true }
        showStatus()
    }

    private func showHeader() {
        let trail = FolderPath.breadcrumbs(to: folder, drives: drives).map { (url: $0, name: name(of: $0)) }
        header.show(history: history, trail: trail, mode: options.mode)
    }

    private func showStatus() {
        let chosen = selectedItems
        let count = items.count == 1 ? "1 item" : "\(items.count.formatted()) items"
        guard !chosen.isEmpty else { return status.stringValue = count }
        let sizes = chosen.compactMap(\.size)
        let total = sizes.count == chosen.count ? ", \(ExplorerFormat.size(sizes.reduce(0, +)))" : ""
        status.stringValue = "\(chosen.count.formatted()) of \(count) selected\(total)"
    }

    private func name(of folder: URL) -> String { FileManager.default.displayName(atPath: folder.path) }
}
