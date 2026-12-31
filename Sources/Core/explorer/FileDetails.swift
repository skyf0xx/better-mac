import Foundation

/// The words Windows Explorer uses for a file's type and size.
public enum FileDetails {
    public static let folderType = "File folder"

    private static let types: [String: String] = [
        "app": "Application", "txt": "Text Document", "rtf": "Rich Text Document", "doc": "Word Document", "docx": "Word Document",
        "xls": "Excel Worksheet", "xlsx": "Excel Worksheet", "ppt": "PowerPoint Presentation", "pptx": "PowerPoint Presentation",
        "pdf": "PDF Document", "htm": "HTML Document", "html": "HTML Document", "zip": "Compressed (zipped) Folder",
        "tar": "Compressed Archive", "gz": "Compressed Archive", "tgz": "Compressed Archive", "7z": "Compressed Archive",
        "dmg": "Disk Image File", "lnk": "Shortcut",
    ]

    public static func type(fileExtension: String) -> String {
        guard !fileExtension.isEmpty else { return "File" }
        return types[fileExtension.lowercased()] ?? "\(fileExtension.uppercased()) File"
    }

    /// Whole kilobytes, rounded up, as in the Size column.
    public static func columnSize(_ bytes: Int64) -> String {
        "\(((bytes + 1023) / 1024).formatted()) KB"
    }

    /// Three significant digits, as in the status bar and on drives.
    public static func shortSize(_ bytes: Int64) -> String {
        guard bytes >= 1024 else { return "\(bytes) bytes" }
        var value = Double(bytes) / 1024, unit = 0
        let units = ["KB", "MB", "GB", "TB"]
        while value >= 1000, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        let decimals = value < 10 ? 2 : (value < 100 ? 1 : 0)
        return "\(value.formatted(.number.precision(.fractionLength(decimals)))) \(units[unit])"
    }
}
