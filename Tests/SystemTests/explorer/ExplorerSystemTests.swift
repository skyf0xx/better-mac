import DeskCore
import Foundation
import Testing
@testable import DeskSystem

@MainActor
struct ExplorerSystemTests {
    @Test func anAddressRequestReachesItsObserver() async {
        let request = AddressRequest(name: "test.editAddress.\(UUID().uuidString)")
        var received = 0
        let token = request.observe { received += 1 }
        defer { request.stopObserving(token) }
        request.send()
        #expect(await wait { received == 1 })
    }

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "explorer-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder)
    }

    private func wait(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<150 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func readsFilesFoldersPackagesAndLinks() async throws {
        try await withFolder { folder in
            let files = FileManager.default
            try Data("hello".utf8).write(to: folder.appending(path: "a.txt"))
            try Data().write(to: folder.appending(path: ".hidden"))
            try files.createDirectory(at: folder.appending(path: "sub"), withIntermediateDirectories: true)
            try files.createDirectory(at: folder.appending(path: "Tool.app/Contents"), withIntermediateDirectories: true)
            try files.createSymbolicLink(at: folder.appending(path: "link"), withDestinationURL: folder.appending(path: "sub"))
            let items = Dictionary(uniqueKeysWithValues: try await FolderReader.read(folder).map { ($0.url.lastPathComponent, $0) })
            #expect(items.count == 5)
            #expect(items["a.txt"]?.size == 5)
            #expect(items["a.txt"]?.isFolder == false)
            #expect(items[".hidden"]?.isHidden == true)
            #expect(items["sub"]?.isFolder == true)
            #expect(items["sub"]?.size == nil)
            #expect(items["Tool.app"]?.isFolder == false)
            #expect(items["link"]?.isFolder == true)
        }
    }

    @Test func saysWhyAFolderCannotBeRead() async throws {
        try await withFolder { folder in
            await #expect(throws: FolderError.missing) { try await FolderReader.read(folder.appending(path: "none")) }
            let locked = folder.appending(path: "locked")
            try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true, attributes: [.posixPermissions: 0])
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }
            await #expect(throws: FolderError.noPermission) { try await FolderReader.read(locked) }
        }
    }

    @Test func watchesOneFolderOnly() async throws {
        try await withFolder { folder in
            let sub = folder.appending(path: "sub")
            try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            try await Task.sleep(for: .milliseconds(300))
            var changes = 0
            let watcher = FolderWatcher(folder) { changes += 1 }
            try await Task.sleep(for: .milliseconds(500))
            changes = 0
            try Data().write(to: sub.appending(path: "deep.txt"))
            try await Task.sleep(for: .milliseconds(600))
            #expect(changes == 0)
            try Data().write(to: folder.appending(path: "new.txt"))
            #expect(await wait { changes > 0 })
            changes = 0
            try FileManager.default.removeItem(at: folder)
            #expect(await wait { changes > 0 })
            _ = watcher
        }
    }

    @Test func listsTheUsersPlaces() {
        #expect(Places.standardFolders().contains { $0.path == URL.downloadsDirectory.path })
        let space = Places.space(on: URL(filePath: "/"))
        #expect((space?.free ?? 0) > 0 && (space?.usedShare ?? 0) > 0)
        #expect(Places.drives().contains { $0.url.path == "/" })
        #expect(Set(Places.mountedVolumes().map(\.path)).isSuperset(of: Places.drives().map(\.url.path)))
    }

    @Test func recentFilesAreNewestFirst() async {
        let recent = await RecentFiles.load(limit: 5)
        #expect(recent.count <= 5)
        #expect(recent.map(\.used) == recent.map(\.used).sorted(by: >))
    }

    /// The real setting is only read. Changing it would change which app every other app opens folders with.
    @Test func knowsWhichAppsAreInstalled() {
        #expect(DefaultFileManager.isInstalled("com.apple.finder"))
        #expect(!DefaultFileManager.isInstalled("local.macdesktop.missing"))
    }
}

struct CloudFileTests {
    @Test func aFileOnThisMacNeedsNoDownload() {
        #expect(!CloudFile.needsDownload(URL(filePath: "/bin/ls")))
        #expect(!CloudFile.needsDownload(URL(filePath: "/no/such/file")))
    }
}
