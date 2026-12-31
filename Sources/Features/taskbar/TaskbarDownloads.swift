import AppKit
import DeskCore
import DeskRuntime
import DeskSystem
import SwiftUI

/// The Downloads button beside the Recycle Bin, and the list it opens.
@MainActor
@Observable
final class TaskbarDownloads {
    private static let gap: CGFloat = 8
    private static let pictureSide: CGFloat = 28

    private(set) var isOpen = false
    @ObservationIgnored var barHeight = TaskbarSize.standard.barHeight
    @ObservationIgnored var willOpen: () -> Void = {}
    /// A click on the button must not count as a click outside the list.
    @ObservationIgnored var isPointerOnButton = false
    @ObservationIgnored let icon = NSWorkspace.shared.icon(forFile: DownloadsFolder.url.path)

    @ObservationIgnored private let model = DownloadsModel()
    @ObservationIgnored private let pictures = FilePictures()
    @ObservationIgnored private var panel: DownloadsPanel?
    @ObservationIgnored private var host: NSHostingView<DownloadsView>?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var monitors: [Any] = []

    func toggle() {
        if isOpen { return close() }
        willOpen()
        isOpen = true
        Task {
            await reload()
            guard isOpen, panel == nil else { return }
            present()
        }
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        watcher = nil
        let closing = panel
        panel = nil
        host = nil
        closing?.orderOut(nil)
    }

    func openFolder() {
        close()
        openInExplorer(DownloadsFolder.url)
    }

    func buttonMenu() -> NSMenu {
        close()
        let menu = NSMenu()
        menu.addItem(ActionMenuItem("Open") { [weak self] in self?.openFolder() })
        return menu
    }

    /// Reads away from the main thread, because macOS holds the first read until its permission question is answered.
    private func reload() async {
        let result = await Task.detached { Result { try DownloadsFolder.recent() } }.value
        guard isOpen else { return }
        model.fill(result)
        place()
        for row in model.rows {
            Task {
                guard let picture = await pictures.thumbnail(of: row.file.url, modified: row.file.added, side: Self.pictureSide) else { return }
                model.show(picture, for: row.id)
            }
        }
    }

    private func present() {
        let host = NSHostingView(rootView: DownloadsView(
            model: model,
            open: { [weak self] in self?.open($0) },
            menu: { [weak self] in self?.menu(for: $0) ?? NSMenu() },
            dragged: { [weak self] in self?.close() },
            openFolder: { [weak self] in self?.openFolder() }
        ))
        let panel = DownloadsPanel(content: host)
        panel.dismiss = { [weak self] in self?.close() }
        self.host = host
        self.panel = panel
        place()
        panel.makeKeyAndOrderFront(nil)
        watcher = FolderWatcher(DownloadsFolder.url) { [weak self] in Task { await self?.reload() } }
        watchForOutsideClicks()
    }

    private func place() {
        guard let panel, let host, let screen = NSScreen.screens.first else { return }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let origin = NSPoint(x: screen.frame.maxX - size.width - Self.gap, y: screen.frame.minY + barHeight + Self.gap)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    private func watchForOutsideClicks() {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let elsewhere = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        let here = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, event.window !== self.panel, !self.isPointerOnButton { self.close() }
            }
            return event
        }
        monitors = [elsewhere, here].compactMap(\.self)
    }

    /// Folders open in Explorer, as they do everywhere on the taskbar.
    private func open(_ file: Download) {
        close()
        if FolderReader.isBrowsable(file.url) { openInExplorer(file.url) } else { NSWorkspace.shared.open(file.url) }
    }

    /// Explorer shows a folder, or a file selected in its folder.
    private func openInExplorer(_ url: URL) {
        NSWorkspace.shared.open([url], withApplicationAt: Product.explorer, configuration: NSWorkspace.OpenConfiguration())
    }

    private func menu(for file: Download) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionMenuItem("Open") { [weak self] in self?.open(file) })
        menu.addItem(ActionMenuItem("Show in Folder") { [weak self] in
            self?.close()
            self?.openInExplorer(file.url)
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Copy") { [weak self] in
            FileOperations.shared.put([file.url], isCut: false)
            self?.close()
        })
        menu.addItem(ActionMenuItem("Move to Recycle Bin") {
            Task { await FileOperations.shared.trash([file.url], window: nil) }
        })
        return menu
    }
}

struct TaskbarDownloadsView: View {
    let downloads: TaskbarDownloads
    let size: TaskbarSize
    @State private var isHovered = false

    var body: some View {
        Image(nsImage: downloads.icon)
            .resizable()
            .scaledToFit()
            .frame(width: size.iconSize, height: size.iconSize)
            .frame(width: size.buttonSize.width, height: size.buttonSize.height)
            .background(ButtonHighlight(level: downloads.isOpen ? .active : isHovered ? .hover : .none))
            .onHoverAlways {
                isHovered = $0
                downloads.isPointerOnButton = $0
            }
            .overlay { ClickCatcher(click: { downloads.toggle() }, menu: { downloads.buttonMenu() }) }
            .accessibilityElement()
            .accessibilityLabel("Downloads")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { downloads.toggle() }
    }
}
