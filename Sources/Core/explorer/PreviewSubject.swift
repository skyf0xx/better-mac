import Foundation

/// What the preview pane shows for a selection.
public enum PreviewSubject: Equatable, Sendable {
    case nothing
    case several(Int)
    /// A file inside an archive has no file on disk to preview.
    case insideArchive
    case item(FolderItem)

    public init(_ selection: [FolderItem], in location: ExplorerLocation) {
        if selection.count > 1 {
            self = .several(selection.count)
        } else if let item = selection.first {
            self = location.archive == nil ? .item(item) : .insideArchive
        } else {
            self = .nothing
        }
    }
}
