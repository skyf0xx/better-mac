import DeskCore
import Foundation
import Testing
@testable import DeskSystem

struct DownloadsFolderTests {
    @Test func listsFilesByWhenTheyArrived() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let older = folder.appending(path: "older.txt")
        try Data().write(to: older)
        // Edited long ago, but it arrives after the other file.
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: older.path)
        Thread.sleep(forTimeInterval: 1.1)
        try Data().write(to: folder.appending(path: "newer.txt"))
        try Data().write(to: folder.appending(path: ".hidden"))

        #expect(try DownloadsFolder.recent(in: folder).map(\.name) == ["newer.txt", "older.txt"])
    }

    @Test func aFolderThatCannotBeReadIsAnError() {
        #expect(throws: (any Error).self) { try DownloadsFolder.recent(in: URL(filePath: "/no/such/folder")) }
    }
}
