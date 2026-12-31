import Foundation
import Testing
@testable import DeskSystem

struct AppInstallerTests {
    private let files = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appending(path: "install-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func app(in folder: String, version: String) throws -> URL {
        let app = root.appending(path: "\(folder)/Some App.app", directoryHint: .isDirectory)
        try files.createDirectory(at: app, withIntermediateDirectories: true)
        try Data(version.utf8).write(to: app.appending(path: "version"))
        return app
    }

    @Test func installsAndThenReplaces() async throws {
        defer { try? files.removeItem(at: root) }
        let source = try app(in: "image", version: "1")
        let folder = root.appending(path: "Applications", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        for version in ["1", "2"] {
            try Data(version.utf8).write(to: source.appending(path: "version"))
            let made = try await AppInstaller.copy(source, into: folder)
            #expect(try String(contentsOf: made.appending(path: "version"), encoding: .utf8) == version)
            #expect(try files.contentsOfDirectory(atPath: folder.path) == ["Some App.app"])
        }
    }

    @Test func theInstalledCopyIsNotMarkedAsDownloaded() async throws {
        defer { try? files.removeItem(at: root) }
        let source = try app(in: "image", version: "1"), mark = "0083;00000000;Safari;"
        for file in [source, source.appending(path: "version")] {
            #expect(setxattr(file.path, "com.apple.quarantine", mark, mark.utf8.count, 0, 0) == 0)
        }
        let folder = root.appending(path: "Applications", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let made = try await AppInstaller.copy(source, into: folder)
        for file in [made, made.appending(path: "version")] {
            #expect(getxattr(file.path, "com.apple.quarantine", nil, 0, 0, 0) == -1)
        }
        #expect(getxattr(source.path, "com.apple.quarantine", nil, 0, 0, 0) > 0)
    }

    @Test func aFailedCopyLeavesTheOldAppAlone() async throws {
        defer { try? files.removeItem(at: root) }
        let old = try app(in: "Applications", version: "1")
        let folder = old.deletingLastPathComponent()
        await #expect(throws: (any Error).self) {
            try await AppInstaller.copy(root.appending(path: "missing/Some App.app"), into: folder)
        }
        #expect(try String(contentsOf: old.appending(path: "version"), encoding: .utf8) == "1")
        #expect(try files.contentsOfDirectory(atPath: folder.path) == ["Some App.app"])
    }
}
