import DeskCore
import DeskRuntime
import DeskSystem
import Foundation

/// The saved Explorer state, shared by every window.
@MainActor
final class ExplorerStore {
    private static let key = "explorer"
    private let settings: SettingsStore
    private(set) var state: ExplorerState
    var onFavouritesChange: () -> Void = {}

    init(settings: SettingsStore) throws {
        self.settings = settings
        state = try settings.load(ExplorerState.self, for: Self.key) ?? ExplorerState()
    }

    /// The last folder, or home when it is gone.
    var startFolder: URL {
        guard let folder = state.folder, FolderReader.exists(folder) else { return .homeDirectory }
        return folder
    }

    func remember(folder: URL, options: FolderViewOptions) {
        change {
            $0.folder = folder
            $0.options = options
        }
    }

    func setFavourite(_ isFavourite: Bool, _ folder: URL) {
        change { if isFavourite { $0.addFavourite(folder) } else { $0.removeFavourite(folder) } }
        onFavouritesChange()
    }

    func isFavourite(_ folder: URL) -> Bool { state.favourites.contains { $0.path == folder.path } }

    private func change(_ body: (inout ExplorerState) -> Void) {
        var changed = state
        body(&changed)
        guard changed != state else { return }
        state = changed
        // Losing the last folder is not worth interrupting the user for.
        try? settings.save(state, for: Self.key)
    }
}
