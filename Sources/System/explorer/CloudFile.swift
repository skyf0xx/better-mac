import Foundation

public enum CloudFile {
    /// True when reading the file would first download it.
    public static func needsDownload(_ file: URL) -> Bool {
        let status = try? file.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus
        return status == .notDownloaded
    }
}
