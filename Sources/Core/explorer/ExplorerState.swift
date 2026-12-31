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
    public var folder: URL?
    public var options = FolderViewOptions()
    public private(set) var favourites: [URL] = []

    public init() {}

    public mutating func addFavourite(_ folder: URL) {
        guard !favourites.contains(where: { $0.path == folder.path }) else { return }
        favourites.append(folder)
    }

    public mutating func removeFavourite(_ folder: URL) {
        favourites.removeAll { $0.path == folder.path }
    }
}
