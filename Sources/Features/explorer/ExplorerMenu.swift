import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// The context menus, and the menu bar macOS expects every app to have.
@MainActor
enum ExplorerMenu {
    static func placeItems(
        _ location: ExplorerLocation, store: ExplorerStore, open: @escaping @MainActor () -> Void,
        openInNewTab: @escaping @MainActor () -> Void
    ) -> [NSMenuItem] {
        var items: [NSMenuItem] = [ActionMenuItem("Open", handler: open), ActionMenuItem("Open in new tab", handler: openInNewTab)]
        if let folder = location.folder {
            items += [.separator(), pinItem(folder, store: store)]
            if DriveEjector.canEject(folder) { items.append(ActionMenuItem("Eject") { DriveEject.run(folder, window: NSApp.keyWindow) }) }
        }
        return items
    }

    static func contextMenu(for pane: PaneController, store: ExplorerStore, windows: ExplorerWindows) -> NSMenu {
        let menu = NSMenu()
        let selection = pane.selectedItems
        if !selection.isEmpty { menu.addItem(ActionMenuItem("Open") { pane.openSelection() }) }
        if selection.count == 1, selection[0].isFolder {
            let location = ExplorerLocation.at(selection[0].url)
            menu.addItem(ActionMenuItem("Open in new tab") { windows.openTab(location) })
            menu.addItem(ActionMenuItem("Open in new window") { windows.openWindow(location) })
            menu.addItem(.separator())
            menu.addItem(pinItem(selection[0].url, store: store))
        } else if !selection.isEmpty, !selection.contains(where: \.isFolder) {
            OperationMenu.openWith(selection.map(\.url), window: pane.view.window).map(menu.addItem)
        } else if selection.isEmpty, let folder = pane.location.folder {
            menu.addItem(ActionMenuItem("Refresh") { pane.refresh() })
            menu.addItem(.separator())
            menu.addItem(pinItem(folder, store: store))
        }
        if pane.location.folder != nil {
            menu.addItem(.separator())
            OperationMenu.items(for: pane, onSelection: !selection.isEmpty).forEach(menu.addItem)
        }
        menu.autoenablesItems = false
        return menu
    }

    private static func pinItem(_ folder: URL, store: ExplorerStore) -> NSMenuItem {
        let isPinned = store.isPinned(folder)
        return ActionMenuItem(isPinned ? "Unpin from Quick access" : "Pin to Quick access") { store.setPinned(!isPinned, folder) }
    }

    static func menuBar(_ windows: ExplorerWindows) -> [NSMenuItem] {
        let file = NSMenu(title: "File")
        file.items = [
            ActionMenuItem("New Window", key: "n") { windows.openWindow(.home) },
            ActionMenuItem("New Tab", key: "t") { windows.openTab(.home) },
            .separator(),
            ActionMenuItem("Close Tab", key: "w") { windows.active?.closeActiveTab() },
        ]
        let edit = NSMenu(title: "Edit")
        edit.items = [
            NSMenuItem(title: "Undo", action: #selector(PaneController.undo(_:)), keyEquivalent: "z"),
            .separator(),
            NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
        ]
        let go = NSMenu(title: "Go")
        go.items = [
            ActionMenuItem("Back", key: "[") { windows.active?.activePane.goBack() },
            ActionMenuItem("Forward", key: "]") { windows.active?.activePane.goForward() },
            ActionMenuItem("Up", key: "\u{F700}") { windows.active?.activePane.goUp() },
        ]
        let window = NSMenu(title: "Window")
        window.items = [NSMenuItem(title: "Minimise", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")]
        NSApp.windowsMenu = window
        return [file, edit, go, window].map { menu in
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            return item
        }
    }
}
