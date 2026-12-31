import DeskCore

/// What the user can do with files in a pane.
enum FileCommand: CaseIterable, Hashable {
    case newFolder
    case newTextDocument
    case cut
    case copy
    case paste
    case rename
    case delete
    case copyPath
    case properties

    var title: String {
        switch self {
        case .newFolder: "Folder"
        case .newTextDocument: "Text Document"
        case .cut: "Cut"
        case .copy: "Copy"
        case .paste: "Paste"
        case .rename: "Rename"
        case .delete: "Delete"
        case .copyPath: "Copy as path"
        case .properties: "Properties"
        }
    }

    var symbol: String {
        switch self {
        case .newFolder: "folder"
        case .newTextDocument: "doc.text"
        case .cut: "scissors"
        case .copy: "doc.on.doc"
        case .paste: "doc.on.clipboard"
        case .rename: "character.cursor.ibeam"
        case .delete: "trash"
        case .copyPath: "link"
        case .properties: "info.circle"
        }
    }

    /// The commands that would work now.
    static func available(in folder: Bool, isWritable: Bool, selected: Int, holdsFiles: Bool) -> Set<FileCommand> {
        guard folder else { return [] }
        var commands: Set<FileCommand> = [.copyPath, .properties]
        if selected > 0 { commands.insert(.copy) }
        guard isWritable else { return commands }
        commands.formUnion([.newFolder, .newTextDocument])
        if holdsFiles { commands.insert(.paste) }
        if selected > 0 { commands.formUnion([.cut, .delete]) }
        if selected == 1 { commands.insert(.rename) }
        return commands
    }
}
