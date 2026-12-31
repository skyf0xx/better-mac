import DeskCore
import DeskRuntime
import DeskSystem
import Foundation

/// The saved Explorer state, shared by every window.
@MainActor
final class ExplorerStore {
    private static let key = "explorer"
    private let settings: SettingsStore
    let taskbarPins: TaskbarPins
    private let standard: [URL]
    private var state: ExplorerState
    var onQuickAccessChange: () -> Void = {}

    init(settings: SettingsStore, standard: [URL] = Places.standardFolders()) throws {
        self.settings = settings
        taskbarPins = TaskbarPins(settings: settings)
        self.standard = standard
        state = try settings.load(ExplorerState.self, for: Self.key) ?? ExplorerState()
    }

    var options: FolderViewOptions { state.options ?? FolderViewOptions() }

    /// The last location, or Home when it is gone.
    var startLocation: ExplorerLocation {
        guard let location = state.location else { return .home }
        return location.folder.map(FolderReader.exists) == false ? .home : location
    }

    var quickAccess: [URL] { state.quickAccess(standard: standard) }

    func remember(_ location: ExplorerLocation, options: FolderViewOptions) {
        change {
            $0.location = location
            $0.options = options
        }
    }

    func isPinned(_ folder: URL) -> Bool { quickAccess.contains { $0.path == folder.path } }

    func setPinned(_ isPinned: Bool, _ folder: URL) {
        change { $0.setPinned(isPinned, folder, standard: standard) }
        onQuickAccessChange()
    }

    /// `index` is the gap the folder moves into, counted in the list as it is now.
    func movePinned(_ folder: URL, to index: Int) {
        // A drop in the same place must not rebuild the pane, which closes its open folders.
        if change({ $0.movePinned(folder, to: index, standard: standard) }) { onQuickAccessChange() }
    }

    /// - Returns: false when nothing changed.
    @discardableResult
    private func change(_ body: (inout ExplorerState) -> Void) -> Bool {
        var changed = state
        body(&changed)
        guard changed != state else { return false }
        state = changed
        // Losing the last folder is not worth interrupting the user for.
        try? settings.save(state, for: Self.key)
        return true
    }
}
