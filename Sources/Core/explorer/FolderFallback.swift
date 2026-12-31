import Foundation

/// Where a pane goes when the folder it shows disappears.
public enum FolderFallback: Equatable, Sendable {
    case home(driveName: String)
    case parent(URL)

    /// - Parameters:
    ///   - drives: the drives connected before the folder disappeared.
    ///   - connected: the drives connected now.
    public init(missing folder: URL, drives: [URL], connected: [URL], exists: (URL) -> Bool) {
        let gone = drives.filter { drive in !connected.contains { $0.path == drive.path } }
        if let drive = gone.first(where: { FolderPath.contains(folder, in: $0) }) {
            self = .home(driveName: drive.lastPathComponent)
            return
        }
        var parent = folder.deletingLastPathComponent()
        while parent.path != "/", !exists(parent) { parent = parent.deletingLastPathComponent() }
        self = .parent(parent)
    }
}
