import AppKit
import DeskCore
import DeskRuntime
import DeskSystem
import SwiftUI

/// The Recycle Bin at the right end of the taskbar.
@MainActor
@Observable
final class TaskbarBin {
    private(set) var isEmpty = RecycleBin.isEmpty
    @ObservationIgnored private var watcher: FolderWatcher?

    var icon: NSImage { NSImage(named: isEmpty ? NSImage.trashEmptyName : NSImage.trashFullName) ?? NSImage() }

    func start() { watcher = FolderWatcher(RecycleBin.folder) { [weak self] in self?.refresh() } }
    func stop() { watcher = nil }

    func refresh() {
        let now = RecycleBin.isEmpty
        if now != isEmpty { isEmpty = now }
    }

    func open() {
        NSWorkspace.shared.open([RecycleBin.folder], withApplicationAt: Product.explorer, configuration: NSWorkspace.OpenConfiguration())
    }

    func delete(_ files: [URL]) {
        Task {
            await FileOperations.shared.trash(files, window: nil)
            refresh()
        }
    }

    func menu() -> NSMenu {
        refresh()
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(ActionMenuItem("Open") { [weak self] in self?.open() })
        let empty = ActionMenuItem("Empty Recycle Bin…") { [weak self] in
            Task {
                await FileOperations.shared.emptyBin(window: nil)
                self?.refresh()
            }
        }
        empty.isEnabled = !isEmpty
        menu.addItem(empty)
        return menu
    }
}

struct TaskbarBinView: View {
    let bin: TaskbarBin
    let size: TaskbarSize
    @State private var isHovered = false
    @State private var isTargeted = false

    var body: some View {
        Image(nsImage: bin.icon)
            .resizable()
            .scaledToFit()
            .frame(width: size.iconSize, height: size.iconSize)
            .frame(width: size.buttonSize.width, height: size.buttonSize.height)
            .background(RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(isTargeted ? 0.2 : isHovered ? 0.09 : 0)))
            .onHoverAlways { isHovered = $0 }
            .overlay {
                ClickCatcher(
                    click: { bin.open() }, menu: { bin.menu() },
                    fileDrop: ClickCatcher.FileTarget(hover: { isTargeted = $0 }, accept: { bin.delete($0) })
                )
            }
            .accessibilityElement()
            .accessibilityLabel("Recycle Bin")
            .accessibilityValue(bin.isEmpty ? "Empty" : "Has items")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { bin.open() }
    }
}
