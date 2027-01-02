import AppKit
import DeskCore
import DeskRuntime
import DeskSystem
import SwiftUI

/// One window: the bars, the navigation pane and the tabs.
@MainActor
final class ExplorerWindowController: NSWindowController, NSWindowDelegate, NSSplitViewDelegate {
    private static let navigationWidth: CGFloat = 220
    private static let previewWidth: CGFloat = 320
    private static let size = NSSize(width: 1120, height: 700)

    private let store: ExplorerStore
    private let pictures: FilePictures
    private unowned let windows: ExplorerWindows
    private let model = ChromeModel()
    private let tabHolder = NSViewController()
    /// The navigation pane, the tab and, when it is on, the preview pane.
    private let split = NSSplitView()
    private var preview: PreviewPane?
    private var savingWidth: Task<Void, Never>?
    private lazy var navigation = NavigationPane(
        store: store, choose: { [weak self] in self?.activePane.go(to: $0) }, openInNewTab: { [weak self] in self?.openTab($0) }
    )
    private var tabs: [ExplorerTab] = []
    private var activeTab: ExplorerTab

    init(location: ExplorerLocation, store: ExplorerStore, pictures: FilePictures, windows: ExplorerWindows) {
        self.store = store
        self.pictures = pictures
        self.windows = windows
        let box = PaneEventsBox()
        let pane = PaneController(location: location, store: store, pictures: pictures, events: box.events)
        activeTab = ExplorerTab(pane: pane)
        let window = ExplorerWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true
        )
        window.titlebarAppearsTransparent = true
        window.acceptsMouseMovedEvents = true
        window.titleVisibility = .hidden
        window.tabbingMode = .disallowed
        window.minSize = NSSize(width: 640, height: 360)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        box.owner = self
        window.contentView = layout()
        window.setContentSize(Self.size)
        window.center()
        window.setFrameAutosaveName("explorer")
        window.delegate = self
        tabs = [activeTab]
        showTab(activeTab)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ExplorerWindowController is created in code") }

    /// The pane the bars act on.
    var activePane: PaneController { activeTab.active }

    func openTab(_ location: ExplorerLocation, selecting child: URL? = nil) {
        let tab = ExplorerTab(pane: makePane(location))
        tabs.append(tab)
        showTab(tab)
        if let child { tab.active.go(to: location, selecting: child) }
    }

    /// Returns false when no tab shows the location.
    func showTab(showing location: ExplorerLocation) -> Bool {
        guard let tab = tabs.first(where: { $0.active.location == location }) else { return false }
        showTab(tab)
        return true
    }

    func closeActiveTab() { close(activeTab.id) }

    /// The address field takes the keyboard and selects the whole path when it appears.
    func editAddress() { model.isEditingPath = true }

    func quickAccessChanged() {
        navigation.reload()
        tabs.flatMap(\.all).filter { $0.location == .home }.forEach { $0.refresh() }
    }

    func drivesChanged() {
        navigation.reload()
        tabs.flatMap(\.all).forEach { $0.refresh() }
    }

    func textSizeChanged() {
        navigation.textSizeChanged()
        preview?.textSizeChanged()
        tabs.flatMap(\.all).forEach { $0.textSizeChanged() }
    }

    func viewsReplaced() { tabs.flatMap(\.all).forEach { $0.reloadOptions() } }

    func clipboardChanged() { tabs.flatMap(\.all).forEach { $0.clipboardChanged() } }

    /// Another app may have changed the clipboard in the meantime.
    func windowDidBecomeKey(_ notification: Notification) {
        store.remember(activePane.location)
        clipboardChanged()
    }

    func windowWillClose(_ notification: Notification) { windows.closed(self) }

    // MARK: Preview pane

    func previewToggled() {
        showOrHidePreview()
        updateChrome()
    }

    private func showOrHidePreview() {
        guard store.showsPreview != (preview != nil) else { return }
        if let shown = preview {
            shown.show(.nothing)
            shown.removeFromSuperview()
            preview = nil
            return
        }
        let made = PreviewPane()
        preview = made
        split.addArrangedSubview(made)
        // The files take up the change when the window is resized.
        split.setHoldingPriority(.defaultLow + 1, forSubviewAt: 2)
        split.layoutSubtreeIfNeeded()
        let width = store.previewWidth.map { CGFloat($0) } ?? Self.previewWidth
        split.setPosition(split.bounds.width - width - split.dividerThickness, ofDividerAt: 1)
    }

    func splitView(
        _ splitView: NSSplitView, effectiveRect proposed: NSRect, forDrawnRect drawn: NSRect, ofDividerAt index: Int
    ) -> NSRect {
        Dividers.grabArea(of: drawn)
    }

    func splitViewDidResizeSubviews(_ notification: Notification) {
        // Only a divider that moves has an index, a resized window does not.
        guard let preview, notification.userInfo?["NSSplitViewDividerIndex"] as? Int == 1 else { return }
        savingWidth?.cancel()
        savingWidth = Task { [weak self, weak preview] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self, let preview, preview === self.preview else { return }
            store.setPreviewWidth(preview.frame.width)
        }
    }

    // MARK: Tabs

    private func showTab(_ tab: ExplorerTab) {
        activeTab.view.removeFromSuperview()
        activeTab = tab
        fill(tabHolder.view, with: tab.view)
        model.isEditingPath = false
        updateChrome()
        tab.active.takeKeyboard()
    }

    private func close(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        guard tabs.count > 1 else { return window?.performClose(nil) ?? () }
        let closing = tabs.remove(at: index)
        if closing === activeTab { showTab(tabs[min(index, tabs.count - 1)]) } else { updateChrome() }
    }

    private func toggleSplit() {
        if activeTab.isSplit {
            activeTab.unsplit()
        } else {
            activeTab.split(with: makePane(activePane.location))
        }
        updateChrome()
        activePane.takeKeyboard()
    }

    private func applyViewToAllFolders() {
        guard let window else { return }
        let options = activePane.options
        let alert = NSAlert()
        alert.messageText = "Show all folders like this one?"
        alert.informativeText = "Every folder will get this folder’s layout and sorting. This replaces the views you chose for other folders."
        alert.addButton(withTitle: "Apply to All")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [store] in
            if $0 == .alertFirstButtonReturn { store.setOptionsForAllFolders(options) }
        }
    }

    private func makePane(_ location: ExplorerLocation) -> PaneController {
        let box = PaneEventsBox()
        box.owner = self
        return PaneController(location: location, store: store, pictures: pictures, events: box.events)
    }

    fileprivate func paneFocused(_ pane: PaneController) {
        guard activePane !== pane else { return }
        activeTab.activate(pane)
        updateChrome()
    }

    fileprivate func paneChanged(_ pane: PaneController) {
        guard pane === activePane else { return }
        updateChrome()
        store.remember(pane.location)
    }

    fileprivate func menu(for pane: PaneController) -> NSMenu { ExplorerMenu.contextMenu(for: pane, store: store, windows: windows) }

    // MARK: Bars

    private func updateChrome() {
        let pane = activePane
        model.tabs = tabs.map {
            ChromeModel.Tab(id: $0.id, title: LocationNames.name(of: $0.active.location), location: $0.active.location)
        }
        model.selectedTab = activeTab.id
        model.canGoBack = pane.history.canGoBack
        model.canGoForward = pane.history.canGoForward
        model.canGoUp = pane.parentLocation != nil
        model.crumbs = pane.breadcrumbs.map { ChromeModel.Crumb(location: $0, name: LocationNames.name(of: $0)) }
        model.options = pane.options
        model.isSplit = activeTab.isSplit
        model.status = pane.status
        model.showsPreview = store.showsPreview
        preview?.show(PreviewSubject(pane.selectedItems, in: pane.location))
        model.commands = pane.availableCommands
        model.undoTitle = FileOperations.shared.undoTitle
        model.canExtract = pane.extractable != nil
        model.searchText = pane.searchText
        model.searchPrompt = pane.location.isPage ? "Search your files" : "Search \(LocationNames.name(of: pane.location))"
        window?.title = LocationNames.name(of: pane.location)
        navigation.mark(pane.location)
    }

    private func layout() -> NSView {
        let actions = ChromeActions(
            selectTab: { [weak self] id in self.map { me in me.tabs.first { $0.id == id }.map(me.showTab) } },
            closeTab: { [weak self] in self?.close($0) }, newTab: { [weak self] in self?.openTab(.home) },
            back: { [weak self] in self?.activePane.goBack() }, forward: { [weak self] in self?.activePane.goForward() },
            up: { [weak self] in self?.activePane.goUp() }, refresh: { [weak self] in self?.activePane.refresh() },
            go: { [weak self] in self?.activePane.go(to: $0) }, goToText: { [weak self] in self?.go(toTyped: $0) },
            returnToFiles: { [weak self] in self?.activePane.takeKeyboard() },
            showChildren: { [weak self] in self?.showChildren(of: $0) },
            change: { [weak self] in self?.activePane.changeOptions($0) }, applyToAllFolders: { [weak self] in self?.applyViewToAllFolders() },
            toggleSplit: { [weak self] in self?.toggleSplit() },
            togglePreview: { [store] in store.togglePreview() },
            setTextSize: { [weak self] in self?.store.setTextSize($0) },
            perform: { [weak self] in self?.activePane.perform($0) }, undo: { [weak self] in self?.activePane.undoLast() },
            extract: { [weak self] in self?.activePane.extractArchive() }, search: { [weak self] in self?.activePane.search(for: $0) },
            finishSearch: { [weak self] in self?.activePane.finishSearch() }
        )
        let chrome = NSHostingView(rootView: ExplorerChrome(model: model, actions: actions))
        // The tab strip sits in the title bar's space.
        chrome.safeAreaRegions = []
        chrome.sizingOptions = [.intrinsicContentSize]
        let status = NSHostingView(rootView: ExplorerStatusBar(model: model, actions: actions))
        status.sizingOptions = [.intrinsicContentSize]
        tabHolder.view = NSView()
        split.isVertical = true
        split.dividerStyle = .thin
        split.addArrangedSubview(navigation.view)
        split.addArrangedSubview(tabHolder.view)
        split.setHoldingPriority(.defaultLow + 1, forSubviewAt: 0)
        let root = NSView(frame: NSRect(origin: .zero, size: Self.size))
        for part in [chrome, split, status] {
            part.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(part)
            part.leadingAnchor.constraint(equalTo: root.leadingAnchor).isActive = true
            part.trailingAnchor.constraint(equalTo: root.trailingAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            chrome.topAnchor.constraint(equalTo: root.topAnchor),
            split.topAnchor.constraint(equalTo: chrome.bottomAnchor),
            status.topAnchor.constraint(equalTo: split.bottomAnchor),
            status.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            navigation.view.widthAnchor.constraint(greaterThanOrEqualToConstant: 150),
            navigation.view.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
        ])
        root.layoutSubtreeIfNeeded()
        split.setPosition(Self.navigationWidth, ofDividerAt: 0)
        showOrHidePreview()
        split.delegate = self
        return root
    }

    private func fill(_ holder: NSView, with part: NSView) {
        part.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(part)
        NSLayoutConstraint.activate([
            part.topAnchor.constraint(equalTo: holder.topAnchor), part.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            part.leadingAnchor.constraint(equalTo: holder.leadingAnchor), part.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
        ])
    }

    private func go(toTyped text: String) {
        switch TypedAddress(text) {
        case .location(let location):
            activePane.go(to: location)
            activePane.takeKeyboard()
        case .file(let file): activePane.open(file: file)
        case .unknown:
            let alert = NSAlert()
            alert.messageText = "Explorer can’t find “\(text)”"
            alert.informativeText = "Check the spelling and try again."
            if let window { alert.beginSheetModal(for: window) }
        }
    }

    /// The menu behind each arrow in the address bar.
    private func showChildren(of location: ExplorerLocation) {
        let point = NSEvent.mouseLocation
        Task { [weak self, store] in
            let children: [(location: ExplorerLocation, name: String)] = switch location {
            case .home: store.quickAccess.map { (.at($0), LocationNames.name(of: .at($0))) }
            case .thisMac: Places.drives().map { (.at($0.url), $0.name) }
            case .archive: []
            case .folder(let folder):
                FolderSort().sorted(((try? await FolderReader.read(folder)) ?? []).filter { $0.isFolder && !$0.isHidden })
                    .map { (.at($0.url), $0.name) }
            }
            let menu = NSMenu()
            menu.items = children.map { child in
                let item = ActionMenuItem(child.name) { self?.activePane.go(to: child.location) }
                item.image = ExplorerIcons.icon(for: child.location, side: 16)
                return item
            }
            if menu.items.isEmpty {
                let none = NSMenuItem(title: "No folders here", action: nil, keyEquivalent: "")
                none.isEnabled = false
                menu.items = [none]
            }
            menu.popUp(positioning: nil, at: NSPoint(x: point.x - 8, y: point.y - 14), in: nil)
        }
    }
}

/// Lets a pane be made before the window that owns it is ready.
@MainActor
private final class PaneEventsBox {
    weak var owner: ExplorerWindowController?

    var events: PaneController.Events {
        PaneController.Events(
            changed: { [self] in owner?.paneChanged($0) }, focused: { [self] in owner?.paneFocused($0) },
            openInNewTab: { [self] in owner?.openTab($0) }, menu: { [self] in owner?.menu(for: $0) ?? NSMenu() }
        )
    }
}
