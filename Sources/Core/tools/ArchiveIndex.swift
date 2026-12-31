import Foundation

/// The folders and files inside an archive.
public struct ArchiveIndex: Equatable, Sendable {
    private struct Entry: Equatable {
        var isFolder: Bool
        var size: Int64?
        var modified: Date?
    }

    /// By folder path, then by name. The top is "".
    private var folders: [String: [String: Entry]] = ["": [:]]

    public private(set) var totalSize: Int64 = 0

    /// - Parameter listing: an mtree listing, one entry a line.
    public init(listing: String) {
        for line in listing.split(separator: "\n") where line.hasPrefix("./") { add(line) }
    }

    public var isEmpty: Bool { folders[""]?.isEmpty != false }

    /// Nil when the archive has no such folder.
    public func items(in archive: URL, inside folder: String) -> [FolderItem]? {
        folders[folder]?.map { name, entry in
            FolderItem(
                url: archive.appending(path: folder.isEmpty ? name : "\(folder)/\(name)"), name: name, isFolder: entry.isFolder,
                isHidden: name.hasPrefix("."), size: entry.size, modified: entry.modified,
                kind: entry.isFolder ? FileDetails.folderType : FileDetails.type(fileExtension: (name as NSString).pathExtension)
            )
        }
    }

    private mutating func add(_ line: Substring) {
        let fields = line.split(separator: " ")
        let parts = Self.unescape(fields[0].dropFirst(2)).split(separator: "/").map(String.init).filter { $0 != "." }
        // Extraction refuses paths that climb out, and Mac metadata is put back on the files it belongs to.
        guard let name = parts.last, !parts.contains(".."), parts[0] != "__MACOSX", !name.hasPrefix("._"), name != ".DS_Store" else { return }
        var values: [Substring: Substring] = [:]
        for field in fields.dropFirst() {
            let pair = field.split(separator: "=", maxSplits: 1)
            if pair.count == 2 { values[pair[0]] = pair[1] }
        }
        var parent = ""
        for part in parts.dropLast() {
            open(part, in: parent)
            parent = parent.isEmpty ? part : "\(parent)/\(part)"
        }
        let modified = values["time"].flatMap { Double($0) }.map(Date.init(timeIntervalSince1970:))
        if values["type"] == "dir" {
            open(name, in: parent)
            folders[parent]?[name]?.modified = modified
        } else {
            let size = values["size"].flatMap { Int64($0) }
            folders[parent]?[name] = Entry(isFolder: false, size: size, modified: modified)
            totalSize += size ?? 0
        }
    }

    /// Many archives leave out the entries of folders that hold something.
    private mutating func open(_ name: String, in parent: String) {
        let path = parent.isEmpty ? name : "\(parent)/\(name)"
        guard folders[path] == nil else { return }
        folders[path] = [:]
        folders[parent]?[name] = Entry(isFolder: true)
    }

    /// Turns "\040" back into the byte it stands for.
    private static func unescape(_ text: Substring) -> String {
        var bytes: [UInt8] = []
        var rest = Array(text.utf8)[...]
        while let byte = rest.popFirst() {
            let digits = rest.prefix(3)
            if byte == UInt8(ascii: "\\"), digits.count == 3, let value = UInt8(String(decoding: digits, as: UTF8.self), radix: 8) {
                bytes.append(value)
                rest = rest.dropFirst(3)
            } else {
                bytes.append(byte)
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
