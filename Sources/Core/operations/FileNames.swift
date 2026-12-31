import Foundation

/// Names for new, copied and renamed items.
public enum FileNames {
    private static let longest = 255

    /// "Report - Copy.docx", then "Report - Copy (2).docx".
    public static func copy(of name: String, isFolder: Bool, isTaken: (String) -> Bool) -> String {
        let parts = split(name, isFolder: isFolder)
        return free(stem: parts.stem + " - Copy", ending: parts.ending, isTaken: isTaken)
    }

    /// The name itself when it is free, otherwise "Report (2).docx" and so on.
    public static func free(_ name: String, isFolder: Bool, isTaken: (String) -> Bool) -> String {
        let parts = split(name, isFolder: isFolder)
        return free(stem: parts.stem, ending: parts.ending, isTaken: isTaken)
    }

    /// The part a rename starts with selected: everything before the extension.
    public static func stem(of name: String, isFolder: Bool) -> String { split(name, isFolder: isFolder).stem }

    /// Why a name cannot be used, or nil when it can.
    public static func problem(with name: String) -> String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Type a name." }
        if name == "." || name == ".." { return "“\(name)” is reserved by macOS." }
        if name.contains("/") || name.contains("\0") { return "A name can’t contain “/”." }
        if name.utf8.count > longest { return "That name is too long." }
        return nil
    }

    private static func free(stem: String, ending: String, isTaken: (String) -> Bool) -> String {
        var name = stem + ending
        var number = 2
        while isTaken(name) {
            name = "\(stem) (\(number))\(ending)"
            number += 1
        }
        return name
    }

    private static func split(_ name: String, isFolder: Bool) -> (stem: String, ending: String) {
        guard !isFolder, let dot = name.lastIndex(of: "."), dot != name.startIndex, name.index(after: dot) != name.endIndex else {
            return (name, "")
        }
        return (String(name[..<dot]), String(name[dot...]))
    }
}
