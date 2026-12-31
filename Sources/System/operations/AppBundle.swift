import Foundation

/// An app on disk, found directly or through a link to it.
public struct AppBundle: Equatable, Sendable {
    /// The app itself, never the link.
    public let url: URL
    public let bundleID: String?

    /// Returns nil when the item is not an app.
    public init?(_ item: URL) {
        let target = FileLink.target(of: item) ?? item.resolvingSymlinksInPath()
        guard target.pathExtension.lowercased() == "app", FolderReader.exists(target) else { return nil }
        url = target
        bundleID = Bundle(url: target)?.bundleIdentifier
    }
}
