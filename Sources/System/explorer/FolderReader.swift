import DeskCore
import Foundation
import UniformTypeIdentifiers

public enum FolderError: Error, Equatable, Sendable {
    case missing
    /// macOS privacy settings keep this app out.
    case blockedByPrivacy
    /// The folder belongs to another user.
    case noPermission
    case unreadable(String)
}

/// Lists folders away from the main thread.
public enum FolderReader {
    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isPackageKey, .isHiddenKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey,
        .contentTypeKey, .localizedNameKey,
    ]

    @concurrent
    public static func read(_ folder: URL) async throws(FolderError) -> [FolderItem] {
        do {
            return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys)).map(item)
        } catch {
            throw reason(error)
        }
    }

    public static func exists(_ folder: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// Whether the user browses into it, rather than opening it as one file.
    public static func isBrowsable(_ url: URL) -> Bool { item(url).isFolder }

    /// An item that vanishes while it is read is still listed. The next change report removes it.
    private static func item(_ url: URL) -> FolderItem {
        let values = try? url.resourceValues(forKeys: keys)
        let isLink = values?.isSymbolicLink == true
        let isDirectory = isLink ? exists(url) : values?.isDirectory == true
        let isPackage = values?.isPackage == true
        let isFolder = isDirectory && !isPackage
        return FolderItem(
            url: url,
            name: isDirectory ? values?.localizedName ?? url.lastPathComponent : url.lastPathComponent,
            isFolder: isFolder, isHidden: values?.isHidden ?? url.lastPathComponent.hasPrefix("."),
            size: isDirectory ? nil : values?.fileSize.map(Int64.init),
            modified: values?.contentModificationDate,
            kind: isFolder ? "Folder" : values?.contentType?.localizedDescription ?? "Document"
        )
    }

    private static func reason(_ error: any Error) -> FolderError {
        let error = error as NSError
        let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError
        switch cause?.domain == NSPOSIXErrorDomain ? cause?.code : nil {
        case Int(ENOENT), Int(ENOTDIR): return .missing
        case Int(EPERM): return .blockedByPrivacy
        case Int(EACCES): return .noPermission
        default: return .unreadable(error.localizedDescription)
        }
    }
}
