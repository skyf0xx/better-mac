import DeskCore
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct PaneSearchTests {
    private func file(_ name: String) -> FolderItem { FolderItem(url: URL(filePath: "/x/\(name)"), name: name, isFolder: false) }

    @Test func narrowsTheFolderAtOnce() {
        let search = PaneSearch {}
        let own = [file("one.txt"), file("two.txt")]
        #expect(search.results(from: own) == own)
        search.start("ONE", below: nil, showsHidden: false)
        #expect(search.isActive && !search.isRunning)
        #expect(search.results(from: own).map(\.name) == ["one.txt"])
        search.stop()
        #expect(!search.isActive)
        #expect(search.results(from: own) == own)
    }

    @Test func matchesFromBelowFollow() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "search-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appending(path: "sub"), withIntermediateDirectories: true)
        let deep = folder.appending(path: "sub/one deep.txt")
        try Data().write(to: deep)
        let search = PaneSearch {}
        search.start("one", below: folder, showsHidden: false)
        for _ in 0..<150 where search.isRunning { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!search.isRunning)
        #expect(search.results(from: [file("one.txt")]).map(\.name) == ["one.txt", "one deep.txt"])
        try FileManager.default.removeItem(at: deep)
        search.removeMissing()
        #expect(search.results(from: []).isEmpty)
    }
}

@MainActor
struct ArchiveAddressTests {
    @Test func aTypedArchiveOpensLikeAFolder() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).zip")
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(TypedAddress(file.path) == .location(.archive(URL(filePath: file.path), inside: "")))
    }
}
