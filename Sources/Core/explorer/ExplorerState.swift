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

/// What Explorer remembers between launches.
public struct ExplorerState: Codable, Equatable, Sendable {
    public var location: ExplorerLocation?
    public var options: FolderViewOptions?
    /// Nil until the user changes Quick access, which then starts from the standard folders.
    private var pinned: [URL]?

    public init() {}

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
