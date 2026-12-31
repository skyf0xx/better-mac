import AppKit
import QuickLookThumbnailing

/// Icons and content thumbnails for files.
@MainActor
public final class FilePictures {
    private let thumbnails = NSCache<NSString, NSImage>()

    public init() {
        thumbnails.countLimit = 1000
    }

    public func icon(of url: URL) -> NSImage { NSWorkspace.shared.icon(forFile: url.path) }

    /// Nil when the file has no picture of its own. `modified` keeps an edited file from showing its old picture.
    public func thumbnail(of url: URL, modified: Date?, side: CGFloat) async -> NSImage? {
        let key = "\(url.path)|\(modified?.timeIntervalSince1970 ?? 0)|\(side)" as NSString
        if let known = thumbnails.object(forKey: key) { return known }
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: side, height: side), scale: 2, representationTypes: .thumbnail
        )
        // Adds a page outline, without which a blank document is invisible.
        request.iconMode = true
        guard let picture = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return nil }
        thumbnails.setObject(picture.nsImage, forKey: key)
        return picture.nsImage
    }
}
