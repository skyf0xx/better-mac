import AppKit

public struct Place: Equatable, Sendable {
    public let url: URL
    public let name: String

    public init(_ url: URL, name: String? = nil) {
        self.url = url
        self.name = name ?? FileManager.default.displayName(atPath: url.path)
    }
}

/// The user's standard folders and the connected drives.
@MainActor
public enum Places {
    public static func commonFolders() -> [Place] {
        let folders: [URL] = [
            .homeDirectory, .desktopDirectory, .documentsDirectory, .downloadsDirectory, .picturesDirectory, .musicDirectory,
            .moviesDirectory, URL(filePath: "/Applications"),
        ]
        return folders.filter(FolderReader.exists).map { Place($0) }
    }

    /// The top folder of every mounted volume, including ones macOS leaves out of its own lists.
    public static func mountedVolumes() -> [URL] {
        FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? []
    }

    /// The drives worth showing to the user.
    public static func drives() -> [Place] {
        let keys: [URLResourceKey] = [.volumeIsBrowsableKey, .volumeLocalizedNameKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: .skipHiddenVolumes) ?? []
        return urls.compactMap { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            return values?.volumeIsBrowsable == false ? nil : Place(url, name: values?.volumeLocalizedName)
        }
    }
}

/// Reports drives being connected, removed or renamed until it is released.
@MainActor
public final class DriveWatcher {
    private var tokens: [any NSObjectProtocol] = []

    public init(handler: @escaping @MainActor () -> Void) {
        let names = [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification]
        tokens = names.map { name in
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { handler() }
            }
        }
    }

    isolated deinit {
        tokens.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    }
}
