import Darwin
import DeskCore
import Foundation
import Testing
@testable import DeskSystem

private func withFolder(_ body: (URL) async throws -> Void) async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "tools-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { DiskCalls.discard(folder) }
    try await body(folder)
}

private func write(_ text: String, _ url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
}

private func list(_ folder: URL) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }

@discardableResult
private func run(_ tool: String, _ arguments: [String], in folder: URL) -> Int32 {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/\(tool)")
    process.arguments = arguments
    process.currentDirectoryURL = folder
    process.standardError = FileHandle.nullDevice
    try? process.run()
    process.waitUntilExit()
    return process.terminationStatus
}

struct FolderSearchTests {
    private func find(_ text: String, below folder: URL, showsHidden: Bool = false) async throws -> [String] {
        var names: [String] = []
        for await batch in FolderSearch.matches(try #require(NameFilter(text)), below: folder, showsHidden: showsHidden) {
            names += batch.map(\.name)
        }
        return names.sorted()
    }

    @Test func findsItemsBelowButNotTheFoldersOwn() async throws {
        try await withFolder { folder in
            for path in ["note.txt", "a/note 1.txt", "a/b/Note 2.txt", "a/notes/x.txt", ".git/note.txt", "a/T.app/Contents/note.txt"] {
                try write("x", folder.appending(path: path))
            }
            #expect(try await find("note", below: folder) == ["Note 2.txt", "note 1.txt", "notes"])
            #expect(try await find("note", below: folder, showsHidden: true).contains("note.txt"))
            #expect(try await find("t.app", below: folder) == ["T.app"])
        }
    }

    @Test func describesWhatItFinds() async throws {
        try await withFolder { folder in
            try write("hello", folder.appending(path: "a/b.txt"))
            for await batch in FolderSearch.matches(try #require(NameFilter("b.txt")), below: folder, showsHidden: false) {
                #expect(batch.map(\.size) == [5])
                #expect(batch.first?.isFolder == false)
            }
        }
    }
}

struct ArchiveReaderTests {
    private func make(_ name: String, _ options: [String], in folder: URL) throws -> URL {
        try write("hello", folder.appending(path: "src/a [1]*.txt"))
        try write("deep", folder.appending(path: "src/sub/né w.txt"))
        #expect(run("bsdtar", options + ["-cf", name, "src"], in: folder) == 0)
        try FileManager.default.removeItem(at: folder.appending(path: "src"))
        return folder.appending(path: name)
    }

    @Test(arguments: [("a.zip", ["--format", "zip"]), ("a.7z", ["--format", "7zip"]), ("a.tar.gz", ["-z"]), ("a.tar", [])])
    func listsAndExtracts(name: String, options: [String]) async throws {
        try await withFolder { folder in
            let archive = try make(name, options, in: folder)
            let index = try await ArchiveReader.shared.index(of: archive)
            #expect(index.items(in: archive, inside: "src")?.map(\.name).sorted() == ["a [1]*.txt", "sub"])
            #expect(index.totalSize == 9)

            let copy = try await ArchiveReader.openableCopy(of: "src/a [1]*.txt", in: archive)
            #expect(try String(contentsOf: copy, encoding: .utf8) == "hello")
            #expect(access(copy.path, W_OK) != 0)

            let made = try await ArchiveReader.extract(archive, total: index.totalSize, control: TransferControl())
            #expect(made.lastPathComponent == "a")
            #expect(list(made) == ["a [1]*.txt", "sub"])
            #expect(try await ArchiveReader.extract(archive, total: 0, control: TransferControl()).lastPathComponent == "a (2)")
            #expect(list(folder) == ["a", "a (2)", name])
        }
    }

    @Test func looseFilesGetAFolder() async throws {
        try await withFolder { folder in
            try write("1", folder.appending(path: "one.txt"))
            try write("2", folder.appending(path: "two.txt"))
            run("zip", ["-q", "loose.zip", "one.txt", "two.txt"], in: folder)
            let made = try await ArchiveReader.extract(folder.appending(path: "loose.zip"), total: 0, control: TransferControl())
            #expect(made.lastPathComponent == "loose")
            #expect(list(made) == ["one.txt", "two.txt"])
        }
    }

    @Test func badArchivesSayWhyAndLeaveNothing() async throws {
        try await withFolder { folder in
            let good = try make("good.zip", ["--format", "zip"], in: folder)
            let data = try Data(contentsOf: good)
            try data.prefix(data.count / 2).write(to: folder.appending(path: "cut.zip"))
            try write("not an archive", folder.appending(path: "fake.7z"))
            try write("secret", folder.appending(path: "s.txt"))
            run("zip", ["-q", "-P", "pw", "locked.zip", "s.txt"], in: folder)
            let before = list(folder)
            for (name, problem) in [("cut.zip", ArchiveProblem.damaged), ("fake.7z", .damaged), ("locked.zip", .locked)] {
                await #expect(throws: problem) { try await ArchiveReader.extract(folder.appending(path: name), total: 0, control: TransferControl()) }
            }
            await #expect(throws: ArchiveProblem.self) { try await ArchiveReader.shared.index(of: folder.appending(path: "fake.7z")) }
            let stopped = TransferControl()
            stopped.cancel()
            await #expect(throws: ArchiveProblem.cancelled) { try await ArchiveReader.extract(good, total: 0, control: stopped) }
            chmod(folder.path, 0o555)
            await #expect(throws: ArchiveProblem.readOnlyFolder) { try await ArchiveReader.extract(good, total: 0, control: TransferControl()) }
            chmod(folder.path, 0o755)
            #expect(list(folder) == before)
        }
    }

    @Test func nothingLandsOutsideTheTargetFolder() async throws {
        try await withFolder { folder in
            try write("bad", folder.appending(path: "work/escaped.txt"))
            try FileManager.default.createDirectory(at: folder.appending(path: "work/in"), withIntermediateDirectories: true)
            run("bsdtar", ["-cPf", "../../evil.tar", "../escaped.txt"], in: folder.appending(path: "work/in"))
            try FileManager.default.removeItem(at: folder.appending(path: "work"))
            await #expect(throws: ArchiveProblem.self) { try await ArchiveReader.extract(folder.appending(path: "evil.tar"), total: 0, control: TransferControl()) }
            #expect(list(folder) == ["evil.tar"])
        }
    }

    @Test func downloadedArchivesPassOnTheirMark() async throws {
        try await withFolder { folder in
            let archive = try make("web.zip", ["--format", "zip"], in: folder)
            let mark = "0081;00000000;Test;"
            #expect(setxattr(archive.path, "com.apple.quarantine", mark, mark.utf8.count, 0, 0) == 0)
            let made = try await ArchiveReader.extract(archive, total: 0, control: TransferControl())
            #expect(getxattr(made.appending(path: "sub/né w.txt").path, "com.apple.quarantine", nil, 0, 0, 0) > 0)
            let copy = try await ArchiveReader.openableCopy(of: "src/sub/né w.txt", in: archive)
            #expect(getxattr(copy.path, "com.apple.quarantine", nil, 0, 0, 0) > 0)
        }
    }
}
