import Foundation

public enum FolderViewMode: String, Codable, Sendable {
    case list
    case icons
}

/// How a pane shows its folder.
public struct FolderViewOptions: Codable, Equatable, Sendable {
    public var mode = FolderViewMode.list
    public var sort = FolderSort()
    public var showsHidden = false

    public init() {}

    public func arranged(_ items: [FolderItem]) -> [FolderItem] {
        sort.sorted(showsHidden ? items : items.filter { !$0.isHidden })
    }
}

/// The part of the options that each folder has for itself.
private struct FolderView: Codable, Equatable {
    var mode: FolderViewMode
    var sort: FolderSort
}

/// What Explorer remembers between launches.
public struct ExplorerState: Codable, Equatable, Sendable {
    public var location: ExplorerLocation?
    /// Nil until the preview pane is turned on or off.
    public var showsPreview: Bool?
    /// Nil until the preview pane is resized.
    public var previewWidth: Double?
    /// Hidden items for every folder, and the view of folders that were never set.
    private var options: FolderViewOptions?
    /// The folders whose view was set, by path.
    private var views: [String: FolderView]?
    /// Nil until the user changes Quick access, which then starts from the standard folders.
    private var pinned: [URL]?

    public init() {}

    public func options(for location: ExplorerLocation) -> FolderViewOptions {
        var found = options ?? FolderViewOptions()
        if let view = location.path.flatMap({ views?[$0] }) {
            found.mode = view.mode
            found.sort = view.sort
        }
        return found
    }

    public mutating func setOptions(_ new: FolderViewOptions, for location: ExplorerLocation) {
        let old = options(for: location)
        if new.showsHidden != old.showsHidden {
            var shared = options ?? FolderViewOptions()
            shared.showsHidden = new.showsHidden
            options = shared
        }
        if let path = location.path, new.mode != old.mode || new.sort != old.sort {
            views = (views ?? [:]).merging([path: FolderView(mode: new.mode, sort: new.sort)]) { $1 }
        }
    }

    /// Folders that were set on their own lose their view.
    public mutating func setOptionsForAllFolders(_ new: FolderViewOptions) {
        options = new
        views = nil
    }

    public func quickAccess(standard: [URL]) -> [URL] { pinned ?? standard }

    /// A newly pinned folder goes last.
    public mutating func setPinned(_ isPinned: Bool, _ folder: URL, standard: [URL]) {
        var folders = quickAccess(standard: standard).filter { $0.path != folder.path }
        if isPinned { folders.append(folder) }
        pinned = folders
    }

    /// Moves a pinned folder into the gap before `index`, counted in the list as it is now. The end of the list is `count`.
    public mutating func movePinned(_ folder: URL, to index: Int, standard: [URL]) {
        var folders = quickAccess(standard: standard)
        guard let from = folders.firstIndex(where: { $0.path == folder.path }) else { return }
        let moved = folders.remove(at: from)
        folders.insert(moved, at: min(max(index > from ? index - 1 : index, 0), folders.count))
        guard folders != quickAccess(standard: standard) else { return }
        pinned = folders
    }
}
