import AppKit
import DeskCore
import DeskSystem

/// Every open Explorer window.
@MainActor
final class ExplorerWindows {
    private let store: ExplorerStore
    private let pictures = FilePictures()
    private var controllers: [ExplorerWindowController] = []
    private var driveWatcher: DriveWatcher?

    init(store: ExplorerStore) {
        self.store = store
        store.onQuickAccessChange = { [weak self] in self?.controllers.forEach { $0.quickAccessChanged() } }
        store.onTextSizeChange = { [weak self] in self?.controllers.forEach { $0.textSizeChanged() } }
        store.onPreviewToggle = { [weak self] in self?.controllers.forEach { $0.previewToggled() } }
        store.onViewsReplaced = { [weak self] in self?.controllers.forEach { $0.viewsReplaced() } }
        FileOperations.shared.onChange = { [weak self] in self?.controllers.forEach { $0.clipboardChanged() } }
        driveWatcher = DriveWatcher { [weak self] in self?.controllers.forEach { $0.drivesChanged() } }
    }

    /// The window the menus act on.
    var active: ExplorerWindowController? {
        let front = NSApp.keyWindow ?? NSApp.mainWindow
        return controllers.first { $0.window === front } ?? controllers.last
    }

    /// Does nothing unless an Explorer window has the keyboard.
    func editAddress() { controllers.first { $0.window?.isKeyWindow == true }?.editAddress() }

    func openWindow(_ location: ExplorerLocation, selecting child: URL? = nil) {
        let controller = ExplorerWindowController(location: location, store: store, pictures: pictures, windows: self)
        if let other = active?.window {
            controller.window?.setFrameTopLeftPoint(NSPoint(x: other.frame.minX + 26, y: other.frame.maxY - 26))
        }
        controllers.append(controller)
        controller.showWindow(nil)
        controller.activePane.takeKeyboard()
        if let child { controller.activePane.go(to: location, selecting: child) }
    }

    func openTab(_ location: ExplorerLocation) {
        if let active { active.openTab(location) } else { openWindow(location) }
    }

    /// Shows folders, and files inside their folder, that another app asked for.
    func open(_ requests: [URL]) {
        for url in requests {
            let isFolder = FolderReader.isBrowsable(url)
            let location = ExplorerLocation.at(isFolder ? url : url.deletingLastPathComponent())
            let child = isFolder ? nil : url
            if let known = controllers.first(where: { $0.showTab(showing: location) }) {
                known.window?.makeKeyAndOrderFront(nil)
                if let child { known.activePane.go(to: location, selecting: child) }
            } else if let active {
                active.openTab(location, selecting: child)
                active.window?.makeKeyAndOrderFront(nil)
            } else {
                openWindow(location, selecting: child)
            }
        }
        NSApp.activate()
    }

    func closed(_ controller: ExplorerWindowController) { controllers.removeAll { $0 === controller } }
}
