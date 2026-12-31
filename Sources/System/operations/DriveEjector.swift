import Foundation

/// Safely removes external drives, disk images and network drives.
public enum DriveEjector {
    public static func canEject(_ drive: URL) -> Bool {
        let keys: Set<URLResourceKey> = [.isVolumeKey, .volumeIsRootFileSystemKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsLocalKey, .volumeIsInternalKey]
        // A URL remembers its first answers, even after the drive is gone.
        var drive = drive
        drive.removeAllCachedResourceValues()
        guard let values = try? drive.resourceValues(forKeys: keys), values.isVolume == true, values.volumeIsRootFileSystem != true else { return false }
        return values.volumeIsEjectable == true || values.volumeIsRemovable == true || values.volumeIsLocal == false || values.volumeIsInternal == false
    }

    /// Throws when an app still uses the drive.
    public static func eject(_ drive: URL) async throws {
        try await FileManager.default.unmountVolume(at: drive, options: [.allPartitionsAndEjectDisk, .withoutUI])
    }
}
