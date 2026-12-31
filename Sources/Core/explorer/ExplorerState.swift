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
}
