import Foundation

/// Runs the Mac's own `bsdtar`, which reads zip, tar and 7z, and refuses entries that would land outside the target folder.
enum ArchiveTool {
    private static let checkInterval: UInt32 = 30_000

    /// Blocks until the tool ends. Call it away from the main thread.
    static func run(_ arguments: [String], whileRunning: () -> Bool = { true }) throws(ArchiveProblem) -> Data {
        let logs = URL.temporaryDirectory.appending(path: "archive-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: logs) }
        let output = logs.appending(path: "output"), errors = logs.appending(path: "errors")
        let process = Process()
        do {
            try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
            for log in [output, errors] { FileManager.default.createFile(atPath: log.path, contents: nil) }
            process.executableURL = URL(filePath: "/usr/bin/bsdtar")
            process.arguments = arguments
            // Names outside ASCII cannot be converted without a UTF-8 locale.
            process.environment = ["LC_ALL": "en_US.UTF-8"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = try FileHandle(forWritingTo: output)
            process.standardError = try FileHandle(forWritingTo: errors)
            try process.run()
        } catch {
            throw .failed(error.localizedDescription)
        }
        while process.isRunning {
            guard whileRunning() else {
                process.terminate()
                process.waitUntilExit()
                throw .cancelled
            }
            usleep(checkInterval)
        }
        if process.terminationStatus != 0 {
            throw problem(String(decoding: (try? Data(contentsOf: errors)) ?? Data(), as: UTF8.self))
        }
        return (try? Data(contentsOf: output)) ?? Data()
    }

    private static func problem(_ message: String) -> ArchiveProblem {
        let message = message.lowercased()
        if message.contains("passphrase") || message.contains("encrypt") { return .locked }
        if message.contains("no space left") { return .failed("There isn’t enough space on the drive.") }
        if message.contains("permission denied") || message.contains("not permitted") { return .failed("You don’t have permission to read it.") }
        return .damaged
    }
}
