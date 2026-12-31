import AppKit
import DeskCore
import DeskRuntime
import DeskSystem
import UniformTypeIdentifiers

/// The parts of the right-click menu that act on files.
@MainActor
enum OperationMenu {
    /// - Parameter onSelection: false for a right click on the empty part of a folder.
    static func items(for pane: PaneController, onSelection: Bool) -> [NSMenuItem] {
        guard onSelection else {
            let undo = FileOperations.shared.undoTitle.map { [ActionMenuItem($0) { pane.undoLast() }] } ?? []
            return undo + [item(.paste, pane), .separator(), newItems(pane), .separator(), item(.copyPath, pane), .separator(), item(.properties, pane)]
        }
        var paste: [NSMenuItem] = []
        if pane.selectedItems.count == 1, pane.selectedItems[0].isFolder {
            let folder = pane.selectedItems[0].url
            let isPossible = FileOperations.shared.clipboard.holdsFiles && FileTransfer.canChange(folder)
            paste = [item(.paste, isEnabled: isPossible) { pane.paste(into: folder) }]
        }
        return [item(.cut, pane), item(.copy, pane)] + paste
            + [item(.copyPath, pane), .separator(), item(.rename, pane), item(.delete, pane), .separator(), item(.properties, pane)]
    }

    static func openWith(_ files: [URL], window: NSWindow?) -> NSMenuItem? {
        guard let first = files.first else { return nil }
        let menu = NSMenu()
        menu.items = OpenWith.apps(for: first).map { app in
            let item = ActionMenuItem(app.name) { open(files, with: app.url, window: window) }
            let icon = NSWorkspace.shared.icon(forFile: app.url.path)
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
            return item
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        menu.addItem(ActionMenuItem("Choose another app…") { chooseApp(for: files, window: window) })
        let item = NSMenuItem(title: "Open with", action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func newItems(_ pane: PaneController) -> NSMenuItem {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.items = [item(.newFolder, pane), item(.newTextDocument, pane)]
        let item = NSMenuItem(title: "New", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "plus.circle", accessibilityDescription: nil)
        item.submenu = menu
        return item
    }

    private static func item(_ command: FileCommand, _ pane: PaneController) -> NSMenuItem {
        item(command, isEnabled: pane.availableCommands.contains(command)) { pane.perform(command) }
    }

    private static func item(_ command: FileCommand, isEnabled: Bool, run: @escaping @MainActor () -> Void) -> NSMenuItem {
        let item = ActionMenuItem(command.title, handler: run)
        item.image = NSImage(systemSymbolName: command.symbol, accessibilityDescription: nil)
        item.isEnabled = isEnabled
        return item
    }

    private static func chooseApp(for files: [URL], window: NSWindow?) {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = "Open"
        guard panel.runModal() == .OK, let app = panel.url else { return }
        open(files, with: app, window: window)
    }

    private static func open(_ files: [URL], with app: URL, window: NSWindow?) {
        Task {
            do { try await OpenWith.open(files, with: app) } catch {
                if let window { _ = await NSAlert(error: error).beginSheetModal(for: window) }
            }
        }
    }
}
