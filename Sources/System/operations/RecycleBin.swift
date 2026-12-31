import DeskCore
import Foundation

/// The user's macOS Trash.
public enum RecycleBin {
    public static let folder = URL.homeDirectory.appending(path: ".Trash", directoryHint: .isDirectory)

    public static func isBin(_ url: URL) -> Bool { url.path == folder.path }
    public static func contains(_ item: URL) -> Bool { item.standardizedFileURL.path.hasPrefix(folder.path + "/") }

    public static var isEmpty: Bool { isEmpty(folder) }

    /// Reads only the folder's own details, because listing the Trash needs Full Disk Access. A folder has two links, and one
    /// more for each item.
    static func isEmpty(_ folder: URL) -> Bool {
        guard let info = DiskCalls.info(folder) else { return true }
        let settings = DiskCalls.exists(folder.appending(path: ".DS_Store")) ? 1 : 0
        return Int(info.st_nlink) - 2 - settings <= 0
    }

    /// Has Finder delete everything in the Trash of every drive. macOS asks once whether this app may control Finder.
    @concurrent
    public static func empty() async throws(OperationProblem) {
        let process = Process()
        let errors = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", "with timeout of 3600 seconds", "-e", "tell application \"Finder\" to empty trash", "-e", "end timeout"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        do { try process.run() } catch { throw OperationProblem(error.localizedDescription) }
        let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        if process.terminationStatus != 0 { throw OperationProblem(reason(message)) }
    }

    static func reason(_ message: String) -> String {
        message.contains("-1743")
            ? "Allow it to control Finder in System Settings, under Privacy & Security, Automation."
            : "Finder could not empty it."
    }
}
