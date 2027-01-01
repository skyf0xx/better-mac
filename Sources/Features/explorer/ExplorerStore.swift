import DeskCore
import DeskRuntime
import DeskSystem
import Foundation

/// The saved Explorer state, shared by every window.
@MainActor
final class ExplorerStore {
    private static let key = "explorer"
    private static let textKey = "explorerText"
    private let settings: SettingsStore
    let taskbarPins: TaskbarPins
    private let standard: [URL]
    private var state: ExplorerState
    var onQuickAccessChange: () -> Void = {}
    var onTextSizeChange: () -> Void = {}
    var onPreviewToggle: () -> Void = {}
    /// Every folder got the same view.
    var onViewsReplaced: () -> Void = {}

    init(settings: SettingsStore, standard: [URL] = Places.standardFolders()) throws {
        self.settings = settings
        taskbarPins = TaskbarPins(settings: settings)
        self.standard = standard
        state = try settings.load(ExplorerState.self, for: Self.key) ?? ExplorerState()
        // A text size that cannot be read is not worth keeping Explorer from opening.
        ExplorerText.shared.size = (try? settings.load(ExplorerTextSize.self, for: Self.textKey)) ?? .medium
    }

    func options(for location: ExplorerLocation) -> FolderViewOptions { state.options(for: location) }

    func setOptions(_ options: FolderViewOptions, for location: ExplorerLocation) {
        change { $0.setOptions(options, for: location) }
    }

    func setOptionsForAllFolders(_ options: FolderViewOptions) {
        if change({ $0.setOptionsForAllFolders(options) }) { onViewsReplaced() }
    }

    /// The last location, or Home when it is gone.
    var startLocation: ExplorerLocation {
        guard let location = state.location else { return .home }
        return location.folder.map(FolderReader.exists) == false ? .home : location
    }

    func setTextSize(_ size: ExplorerTextSize) {
        guard size != ExplorerText.shared.size else { return }
        ExplorerText.shared.size = size
        try? settings.save(size, for: Self.textKey)
        onTextSizeChange()
    }

    /// One size up or down, stopping at the ends.
    func stepTextSize(by step: Int) {
        let sizes = ExplorerTextSize.allCases
        guard let index = sizes.firstIndex(of: ExplorerText.shared.size) else { return }
        setTextSize(sizes[min(max(index + step, 0), sizes.count - 1)])
    }

    var showsPreview: Bool { state.showsPreview ?? false }

    func togglePreview() {
        change { $0.showsPreview = !showsPreview }
        onPreviewToggle()
    }

    var previewWidth: Double? { state.previewWidth }

    func setPreviewWidth(_ width: Double) { change { $0.previewWidth = width } }

    var quickAccess: [URL] { state.quickAccess(standard: standard) }

    func remember(_ location: ExplorerLocation) {
        change { $0.location = location }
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
