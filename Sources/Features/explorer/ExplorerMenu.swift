import AppKit
import DeskCore
import DeskRuntime

/// Explorer's menu bar and context menu.
@MainActor
final class ExplorerMenu: NSObject, NSMenuDelegate {
    private let windows: ExplorerWindows
    private let view = NSMenu(title: "View")

    init(windows: ExplorerWindows) {
        self.windows = windows
        super.init()
        view.delegate = self
    }

    private var active: ExplorerWindowController? { windows.active }
    private var pane: PaneController? { active?.activePane }

    func menus() -> [NSMenuItem] {
        let file = NSMenu(title: "File")
        file.items = [
            item("New Window", "n") { [weak self] in self?.pane.map { self?.windows.openWindow($0.folder) } },
            item("New Tab", "t") { [weak self] in self?.active.map { $0.openTab($0.activePane.folder) } },
            .separator(),
            item("Open", "o") { [weak self] in self?.pane?.openSelection() },
            .separator(),
            NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
        ]
        let edit = NSMenu(title: "Edit")
        edit.items = [
            NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
        ]
        let go = NSMenu(title: "Go")
        go.items = [
            item("Back", "[") { [weak self] in self?.pane?.goBack() },
            item("Forward", "]") { [weak self] in self?.pane?.goForward() },
            item("Up One Folder", Self.upArrow) { [weak self] in self?.pane?.goUp() },
            item("Open Selection", Self.downArrow) { [weak self] in self?.pane?.openSelection() },
            .separator(),
            item("Home", "h", [.command, .shift]) { [weak self] in self?.pane?.go(to: .homeDirectory) },
        ]
        let window = NSMenu(title: "Window")
        window.items = [NSMenuItem(title: "Minimise", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")]
        NSApp.windowsMenu = window
        return [file, edit, view, go, window].map { menu in
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            return item
        }
    }

    /// Rebuilt on use, so its ticks match the active pane.
    func menuNeedsUpdate(_ menu: NSMenu) {
        let options = pane?.options ?? FolderViewOptions()
        let sort = NSMenu(title: "Sort By")
        sort.items = [("Name", FolderSort.Key.name), ("Date Modified", .modified), ("Type", .kind), ("Size", .size)].map { title, key in
            item(title, "", ticked: options.sort.key == key) { [weak self] in self?.pane?.changeOptions { $0.sort.choose(key) } }
        }
        let sortItem = NSMenuItem(title: "Sort By", action: nil, keyEquivalent: "")
        sortItem.submenu = sort
        menu.items = [
            item("As List", "1", ticked: options.mode == .list) { [weak self] in self?.pane?.changeOptions { $0.mode = .list } },
            item("As Icons", "2", ticked: options.mode == .icons) { [weak self] in self?.pane?.changeOptions { $0.mode = .icons } },
            .separator(),
            sortItem,
            item("Show Hidden Files", ".", [.command, .shift], ticked: options.showsHidden) { [weak self] in
                self?.pane?.changeOptions { $0.showsHidden.toggle() }
            },
            .separator(),
            item("Split Pane", "\\", ticked: active?.isSplit == true) { [weak self] in self?.active?.toggleSplit() },
        ]
    }

    static func contextMenu(
        for pane: PaneController, in controller: ExplorerWindowController, store: ExplorerStore, openWindow: @escaping (URL) -> Void
    ) -> NSMenu {
        let menu = NSMenu()
        let selection = pane.selectedItems
        if !selection.isEmpty { menu.addItem(ActionMenuItem("Open") { pane.openSelection() }) }
        let folder = selection.isEmpty ? pane.folder : (selection.count == 1 && selection[0].isFolder ? selection[0].url : nil)
        if let folder {
            menu.addItem(ActionMenuItem("Open in New Tab") { controller.openTab(folder) })
            menu.addItem(ActionMenuItem("Open in New Window") { openWindow(folder) })
            menu.addItem(.separator())
            menu.addItem(favouriteItem(folder, store: store))
        }
        return menu
    }

    static func favouriteItem(_ folder: URL, store: ExplorerStore) -> NSMenuItem {
        let isFavourite = store.isFavourite(folder)
        return ActionMenuItem(isFavourite ? "Remove from Favourites" : "Add to Favourites") { store.setFavourite(!isFavourite, folder) }
    }

    private static let upArrow = "\u{F700}"
    private static let downArrow = "\u{F701}"

    private func item(
        _ title: String, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command, ticked: Bool = false,
        action: @escaping @MainActor () -> Void
    ) -> NSMenuItem {
        let item = ActionMenuItem(title, key: key, checked: ticked, handler: action)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}
