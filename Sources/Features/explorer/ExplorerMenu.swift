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
        if let folder = location.folder, RecycleBin.isBin(folder) {
            items += [.separator(), emptyBinItem()]
        } else if let folder = location.folder {
            items += [.separator(), pinItem(folder, store: store)]
            if DriveEjector.canEject(folder) { items.append(ActionMenuItem("Eject") { DriveEject.run(folder, window: NSApp.keyWindow) }) }
        }
        return items
    }

    static func contextMenu(for pane: PaneController, store: ExplorerStore, windows: ExplorerWindows) -> NSMenu {
        let menu = NSMenu()
        let selection = pane.selectedItems
        if !selection.isEmpty { menu.addItem(ActionMenuItem("Open") { pane.openSelection() }) }
        let apps = pane.location.folder == nil ? [] : selection.compactMap { AppBundle($0.url) }
        if apps.isEmpty, pane.canPreview { menu.addItem(ActionMenuItem("Preview") { pane.togglePreview() }) }
        if !apps.isEmpty {
            if selection.count == 1 { AppMenu.items(for: apps[0], pane: pane, pins: store.taskbarPins).forEach(menu.addItem) }
        } else if selection.count == 1, let location = pane.destination(of: selection[0]) {
            menu.addItem(ActionMenuItem("Open in new tab") { windows.openTab(location) })
            menu.addItem(ActionMenuItem("Open in new window") { windows.openWindow(location) })
            if let folder = location.folder {
                menu.addItem(.separator())
                menu.addItem(pinItem(folder, store: store))
            } else if pane.location.archive == nil {
                OperationMenu.openWith([selection[0].url], window: pane.view.window).map(menu.addItem)
            }
        } else if !selection.isEmpty, pane.location.archive == nil, !selection.contains(where: \.isFolder) {
            OperationMenu.openWith(selection.map(\.url), window: pane.view.window).map(menu.addItem)
        } else if selection.isEmpty, let folder = pane.location.folder {
            menu.addItem(ActionMenuItem("Refresh") { pane.refresh() })
            menu.addItem(.separator())
            if RecycleBin.isBin(folder) {
                menu.addItem(emptyBinItem())
                menu.autoenablesItems = false
                return menu
            }
            menu.addItem(pinItem(folder, store: store))
        }
        if let item = selection.first, selection.count == 1, let folder = pane.location.folder,
           item.url.deletingLastPathComponent().path != folder.path {
            menu.addItem(ActionMenuItem("Open file location") { pane.go(to: .at(item.url.deletingLastPathComponent()), selecting: item.url) })
        }
        if pane.extractable != nil {
            menu.addItem(.separator())
            menu.addItem(ActionMenuItem("Extract all") { pane.extractArchive() })
        }
        if pane.location.folder != nil {
            menu.addItem(.separator())
            OperationMenu.items(for: pane, onSelection: !selection.isEmpty).forEach(menu.addItem)
        }
        menu.autoenablesItems = false
        return menu
    }

    private static func emptyBinItem() -> NSMenuItem {
        let item = ActionMenuItem("Empty Recycle Bin…") { Task { await FileOperations.shared.emptyBin(window: NSApp.keyWindow) } }
        item.isEnabled = !RecycleBin.isEmpty
        return item
    }

    private static func pinItem(_ folder: URL, store: ExplorerStore) -> NSMenuItem {
        let isPinned = store.isPinned(folder)
        return ActionMenuItem(isPinned ? "Unpin from Quick access" : "Pin to Quick access") { store.setPinned(!isPinned, folder) }
    }

    static func menuBar(_ windows: ExplorerWindows, store: ExplorerStore) -> [NSMenuItem] {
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
        let view = NSMenu(title: "View")
        // ⌘= is the same key as ⌘+ without Shift.
        let unshifted = ActionMenuItem("Bigger Text", key: "=") { store.stepTextSize(by: 1) }
        unshifted.isHidden = true
        unshifted.allowsKeyEquivalentWhenHidden = true
        view.items = [
            ActionMenuItem("Bigger Text", key: "+") { store.stepTextSize(by: 1) },
            unshifted,
            ActionMenuItem("Smaller Text", key: "-") { store.stepTextSize(by: -1) },
            ActionMenuItem("Default Text Size", key: "0") { store.setTextSize(.medium) },
            .separator(),
            // A capital letter means Shift.
            ActionMenuItem("Show or Hide Preview Pane", key: "P") { store.togglePreview() },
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
        return [file, edit, view, go, window].map { menu in
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            return item
        }
    }
}
