import AppKit
import DeskSystem

/// Every open Explorer window and tab.
@MainActor
final class ExplorerWindows {
    private let store: ExplorerStore
    private let pictures = FilePictures()
    private var controllers: [ExplorerWindowController] = []
    private var driveWatcher: DriveWatcher?

    init(store: ExplorerStore) {
        self.store = store
        store.onFavouritesChange = { [weak self] in self?.controllers.forEach { $0.placesChanged() } }
        driveWatcher = DriveWatcher { [weak self] in self?.controllers.forEach { $0.drivesChanged() } }
    }

    /// The window the menus act on.
    var active: ExplorerWindowController? {
        let front = NSApp.keyWindow ?? NSApp.mainWindow
        return controllers.first { $0.window === front } ?? controllers.last
    }

    func openWindow(_ folder: URL) {
        let controller = make(folder)
        if let other = active?.window, let window = controller.window {
            window.setFrameTopLeftPoint(NSPoint(x: other.frame.minX + 26, y: other.frame.maxY - 26))
        }
        controllers.append(controller)
        controller.showWindow(nil)
        controller.activePane.takeKeyboard()
    }

    func openTab(_ folder: URL, beside other: ExplorerWindowController) {
        let controller = make(folder)
        guard let window = controller.window else { return }
        controllers.append(controller)
        other.window?.addTabbedWindow(window, ordered: .above)
        window.makeKeyAndOrderFront(nil)
        controller.activePane.takeKeyboard()
    }

    /// Shows folders, and files inside their folder, that another app asked for.
    func open(_ requests: [URL]) {
        for url in requests {
            let isFolder = FolderReader.isBrowsable(url)
            let folder = isFolder ? url : url.deletingLastPathComponent()
            if let known = controllers.first(where: { $0.activePane.folder.path == folder.path }) {
                known.window?.makeKeyAndOrderFront(nil)
            } else if let active {
                openTab(folder, beside: active)
            } else {
                openWindow(folder)
            }
            if !isFolder { active?.activePane.go(to: folder, selecting: url) }
        }
        NSApp.activate()
    }

    private func make(_ folder: URL) -> ExplorerWindowController {
        ExplorerWindowController(folder: folder, store: store, pictures: pictures, events: ExplorerWindowController.Events(
            openTab: { [weak self] in self?.openTab($0, beside: $1) },
            openWindow: { [weak self] in self?.openWindow($0) },
            closed: { [weak self] closed in self?.controllers.removeAll { $0 === closed } }
        ))
    }
}
