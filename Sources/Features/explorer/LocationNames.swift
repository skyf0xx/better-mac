import DeskCore
import DeskSystem
import Foundation

@MainActor
enum LocationNames {
    static let home = "Home"
    static let thisMac = "This Mac"
    static let recycleBin = "Recycle Bin"

    static func name(of location: ExplorerLocation) -> String {
        switch location {
        case .home: home
        case .thisMac: thisMac
        case .folder(let folder) where RecycleBin.isBin(folder): recycleBin
        case .folder(let folder): FileManager.default.displayName(atPath: folder.path)
        case .archive(let file, let inside): inside.split(separator: "/").last.map(String.init) ?? file.lastPathComponent
        }
    }
}

/// What the user typed in the address bar.
@MainActor
enum TypedAddress: Equatable {
    case location(ExplorerLocation)
    case file(URL)
    case unknown

    init(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let names = [LocationNames.home: ExplorerLocation.home, LocationNames.thisMac: .thisMac, LocationNames.recycleBin: .at(RecycleBin.folder)]
        if let known = names.first(where: { $0.key.caseInsensitiveCompare(text) == .orderedSame }) {
            self = .location(known.value)
            return
        }
        let path = (text as NSString).expandingTildeInPath
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path) else {
            self = .unknown
            return
        }
        let url = URL(filePath: path)
        if ArchiveFile.isArchive(url), !FolderReader.isBrowsable(url) {
            self = .location(.archive(url, inside: ""))
        } else {
            self = FolderReader.isBrowsable(url) ? .location(.at(url)) : .file(url)
        }
    }
}
