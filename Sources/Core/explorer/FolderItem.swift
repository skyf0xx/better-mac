import Foundation

/// One file or folder in a listing.
public struct FolderItem: Equatable, Sendable, Identifiable {
    public let url: URL
    public let name: String
    /// True for folders the user can browse into. Apps and other packages count as files.
    public let isFolder: Bool
    public let isHidden: Bool
    /// Nil for folders, and when macOS does not say.
    public let size: Int64?
    public let modified: Date?
    public let kind: String

    public init(url: URL, name: String, isFolder: Bool, isHidden: Bool = false, size: Int64? = nil, modified: Date? = nil, kind: String = "") {
        self.url = url
        self.name = name
        self.isFolder = isFolder
        self.isHidden = isHidden
        self.size = size
        self.modified = modified
        self.kind = kind
    }

    public var id: URL { url }
}
