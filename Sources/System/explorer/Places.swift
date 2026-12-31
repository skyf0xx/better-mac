import AppKit

public struct Place: Equatable, Sendable {
    public let url: URL
    public let name: String

    public init(_ url: URL, name: String? = nil) {
        self.url = url
        self.name = name ?? FileManager.default.displayName(atPath: url.path)
    }
}

public struct DriveSpace: Equatable, Sendable {
    public let free: Int64
    public let total: Int64

    public var usedShare: Double { 1 - Double(free) / Double(total) }
}

/// The user's standard folders and the connected drives.
@MainActor
public enum Places {
    /// The folders Quick access starts with.
    public static func standardFolders() -> [URL] {
        [.desktopDirectory, .downloadsDirectory, .documentsDirectory, .picturesDirectory, .musicDirectory, .moviesDirectory]
            .filter(FolderReader.exists)
    }

    /// Reading these for the first time makes macOS ask the user, once for each.
    public static func askForAccess() {
        Task.detached(priority: .utility) {
            for folder in [URL.desktopDirectory, .documentsDirectory, .downloadsDirectory] {
                _ = try? FileManager.default.contentsOfDirectory(atPath: folder.path)
            }
        }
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

    /// Nil when the drive does not say, as some network drives do not.
    public static func space(on drive: URL) -> DriveSpace? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? drive.resourceValues(forKeys: keys), let total = values.volumeTotalCapacity, total > 0 else { return nil }
        // The first figure counts space macOS can free up, and is zero on drives that do not support it.
        let important = values.volumeAvailableCapacityForImportantUsage ?? 0
        let free = important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0)
        return DriveSpace(free: free, total: Int64(total))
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
