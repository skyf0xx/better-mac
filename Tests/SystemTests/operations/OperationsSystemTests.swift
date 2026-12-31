import DeskCore
import Foundation
import Testing
@testable import DeskSystem

/// Two temporary folders, "from" and "to".
private struct Bench {
    let root: URL
    let from: URL
    let to: URL
    private let files = FileManager.default

    init() throws {
        root = files.temporaryDirectory.appending(path: "operations-\(UUID().uuidString)", directoryHint: .isDirectory)
        from = root.appending(path: "from", directoryHint: .isDirectory)
        to = root.appending(path: "to", directoryHint: .isDirectory)
        for folder in [from, to] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
    }

    func remove() { DiskCalls.discard(root) }

    @discardableResult
    func write(_ text: String, _ path: String) throws -> URL {
        let url = root.appending(path: path)
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }

    func read(_ path: String) -> String? {
        files.contents(atPath: root.appending(path: path).path).map { String(decoding: $0, as: UTF8.self) }
    }

    func list(_ path: String) -> [String] { ((try? files.contentsOfDirectory(atPath: root.appending(path: path).path)) ?? []).sorted() }

    func transfer(
        _ kind: TransferKind, _ paths: [String], to folder: URL? = nil, choice: ClashChoice = .skip, control: TransferControl = TransferControl()
    ) async -> TransferResult {
        let plan = await TransferPlan.make(kind, paths.map { root.appending(path: $0) }, into: folder ?? to, control: control)
        return await FileTransfer.run(plan, clashes: choice, control: control)
    }
}

/// Replaced files really go to the Trash, so tests take their own back out.
private func takeOutOfTrash(_ name: String) -> String? {
    let url = URL.homeDirectory.appending(path: ".Trash/\(name)")
    defer { try? FileManager.default.removeItem(at: url) }
    return FileManager.default.contents(atPath: url.path).map { String(decoding: $0, as: UTF8.self) }
}

struct FileTransferTests {
    @Test func copiesAndMovesFilesAndFolders() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("a", "from/a.txt")
        try bench.write("deep", "from/sub/deep.txt")
        let copied = await bench.transfer(.copy, ["from/a.txt", "from/sub"])
        #expect(copied.failures.isEmpty)
        #expect(copied.made.map(\.lastPathComponent) == ["a.txt", "sub"])
        #expect(bench.read("to/sub/deep.txt") == "deep")
        #expect(bench.list("from") == ["a.txt", "sub"])
        try bench.write("m", "from/m.txt")
        #expect(await bench.transfer(.move, ["from/m.txt"]).failures.isEmpty)
        #expect(bench.read("to/m.txt") == "m")
        #expect(bench.list("from") == ["a.txt", "sub"])
        #expect(bench.list("to") == ["a.txt", "m.txt", "sub"])
    }

    @Test func copyingInPlaceMakesANamedCopyAndMovingInPlaceDoesNothing() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("a", "from/a.txt")
        _ = await bench.transfer(.copy, ["from/a.txt"], to: bench.from)
        _ = await bench.transfer(.copy, ["from/a.txt"], to: bench.from)
        #expect(await bench.transfer(.move, ["from/a.txt"], to: bench.from) == TransferResult())
        #expect(bench.list("from") == ["a - Copy (2).txt", "a - Copy.txt", "a.txt"])
    }

    @Test(arguments: [TransferKind.copy, .move])
    func clashesFollowTheChoice(kind: TransferKind) async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let name = "\(UUID().uuidString).txt"
        try bench.write("new", "from/\(name)")
        try bench.write("old", "to/\(name)")
        let source = bench.root.appending(path: "from/\(name)")
        #expect(await TransferPlan.make(kind, [source], into: bench.to, control: TransferControl()).clashes == [name])

        _ = await bench.transfer(kind, ["from/\(name)"], choice: .skip)
        #expect(bench.read("to/\(name)") == "old")
        #expect(bench.read("from/\(name)") == "new")

        _ = await bench.transfer(kind, ["from/\(name)"], choice: .keepBoth)
        #expect(bench.read("to/\(name)") == "old")
        #expect(bench.read("to/\(name.replacing(".txt", with: " (2).txt"))") == "new")

        try bench.write("newer", "from/\(name)")
        #expect(await bench.transfer(kind, ["from/\(name)"], choice: .replace).failures.isEmpty)
        #expect(bench.read("to/\(name)") == "newer")
        #expect(takeOutOfTrash(name) == "old")
        #expect(bench.read("from/\(name)") == (kind == .copy ? "newer" : nil))
    }

    @Test func foldersWithTheSameNameJoin() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("1", "from/sub/new.txt")
        try bench.write("2", "from/sub/both.txt")
        try bench.write("3", "to/sub/both.txt")
        try bench.write("4", "to/sub/old.txt")
        let result = await bench.transfer(.move, ["from/sub"], choice: .skip)
        #expect(result.made.map(\.lastPathComponent) == ["sub"])
        #expect(bench.list("to/sub") == ["both.txt", "new.txt", "old.txt"])
        #expect(bench.read("to/sub/both.txt") == "3")
        // The skipped file keeps its folder.
        #expect(bench.list("from/sub") == ["both.txt"])
        _ = await bench.transfer(.move, ["from/sub"], choice: .keepBoth)
        #expect(bench.list("from").isEmpty)
        #expect(bench.read("to/sub/both (2).txt") == "2")
    }

    @Test func aFileNeverReplacesAFolder() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("file", "from/thing")
        try bench.write("inside", "to/thing/a.txt")
        #expect(await bench.transfer(.copy, ["from/thing"], choice: .replace).failures.isEmpty)
        #expect(bench.read("to/thing/a.txt") == "inside")
        #expect(bench.read("to/thing (2)") == "file")
    }

    @Test func aFolderCannotGoIntoItself() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("a", "from/sub/a.txt")
        for kind in [TransferKind.copy, .move] {
            let result = await bench.transfer(kind, ["from"], to: bench.from.appending(path: "sub"))
            #expect(result.failures.map(\.name) == ["from"])
        }
        #expect(bench.list("from/sub") == ["a.txt"])
    }

    @Test func aFailureNamesTheItemAndLeavesNothingBehind() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("ok", "from/sub/ok.txt")
        let secret = try bench.write("no", "from/sub/secret.txt")
        try bench.write("fine", "from/fine.txt")
        chmod(secret.path, 0)
        let result = await bench.transfer(.copy, ["from/sub", "from/missing", "from/fine.txt"])
        #expect(Set(result.failures.map(\.name)) == ["sub", "missing"])
        #expect(bench.list("to") == ["fine.txt"])
        #expect(bench.list("from/sub") == ["ok.txt", "secret.txt"])
    }

    @Test func aFailedReplacementKeepsTheOldFile() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let name = "\(UUID().uuidString).txt"
        let source = try bench.write("new", "from/\(name)")
        try bench.write("old", "to/\(name)")
        lchflags(source.path, UInt32(UF_IMMUTABLE))
        let result = await bench.transfer(.move, ["from/\(name)"], choice: .replace)
        #expect(result.failures.map(\.name) == [name])
        #expect(bench.read("to/\(name)") == "old")
        #expect(bench.read("from/\(name)") == "new")
        #expect(bench.list("to") == [name])
    }

    @Test func lockedFilesAndReadOnlyFoldersCopy() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let locked = try bench.write("l", "from/locked.txt")
        try bench.write("r", "from/fixed/r.txt")
        lchflags(locked.path, UInt32(UF_IMMUTABLE))
        chmod(bench.from.appending(path: "fixed").path, 0o555)
        #expect(await bench.transfer(.copy, ["from/locked.txt", "from/fixed"]).failures.isEmpty)
        #expect(bench.read("to/fixed/r.txt") == "r")
        #expect(bench.list("to") == ["fixed", "locked.txt"])
        #expect(DiskCalls.info(bench.to.appending(path: "locked.txt"))?.st_flags == UInt32(UF_IMMUTABLE))
    }

    @Test func cancellingLeavesTheSourceAndNoPartialCopy() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        for index in 0..<50 { try bench.write("x", "from/sub/\(index)") }
        let control = TransferControl()
        let plan = await TransferPlan.make(.copy, [bench.from.appending(path: "sub")], into: bench.to, control: control)
        control.cancel()
        let result = await FileTransfer.run(plan, clashes: .skip, control: control)
        #expect(result.wasCancelled)
        #expect(bench.list("to").isEmpty)
        // Stopped in the middle of a tree.
        var reports = 0
        let copier = TreeCopy(report: { _ in reports += 1 }, isStopped: { reports > 10 })
        #expect(throws: DiskError(code: ECANCELED)) { try copier.copy(bench.from.appending(path: "sub"), to: bench.to.appending(path: "part")) }
        #expect(bench.list("to").isEmpty)
        #expect(bench.list("from/sub").count == 50)
    }

    @Test func linksAreCopiedAsLinks() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try FileManager.default.createSymbolicLink(at: bench.from.appending(path: "link"), withDestinationURL: bench.to)
        #expect(await bench.transfer(.move, ["from/link"]).failures.isEmpty)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: bench.to.appending(path: "link").path) == bench.to.path)
    }

    @Test func movesToAnotherDriveAndReplacesThere() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let image = bench.root.appending(path: "drive.dmg").path, drive = bench.root.appending(path: "drive", directoryHint: .isDirectory)
        try #require(run("create", "-size", "8m", "-fs", "ExFAT", "-volname", "OPSTEST", "-quiet", image) == 0)
        try #require(run("attach", "-nobrowse", "-quiet", "-mountpoint", drive.path, image) == 0)
        defer { _ = run("detach", "-quiet", "-force", drive.path) }
        try bench.write("a", "from/sub/a.txt")
        #expect(!FileTransfer.isOnOneDrive(bench.from, drive))
        let moved = await bench.transfer(.move, ["from/sub"], to: drive)
        #expect(moved.failures.isEmpty)
        #expect(bench.read("drive/sub/a.txt") == "a")
        #expect(bench.list("from").isEmpty)

        try bench.write("b", "from/sub/a.txt")
        #expect(await bench.transfer(.move, ["from/sub"], to: drive, choice: .replace).failures.isEmpty)
        #expect(bench.read("drive/sub/a.txt") == "b")
        #expect(bench.list("from").isEmpty)

        // Too big for the drive: the source stays and nothing partial is left.
        let big = bench.from.appending(path: "big")
        FileManager.default.createFile(atPath: big.path, contents: Data(repeating: 7, count: 12_000_000))
        let full = await bench.transfer(.move, ["from/big"], to: drive)
        #expect(full.failures == [OperationFailure(name: "big", reason: "There isn’t enough space on the drive.")])
        #expect(bench.list("from") == ["big"])
        #expect(!bench.list("drive").contains { $0.contains("big") || $0.hasPrefix(".explorer-") })

        // Undo brings a file back from the other drive.
        try bench.write("u", "from/undo.txt")
        let away = await bench.transfer(.move, ["from/undo.txt"], to: drive)
        #expect(bench.read("drive/undo.txt") == "u" && bench.read("from/undo.txt") == nil)
        #expect(await FileUndo.run(away.undo, control: TransferControl()).failures.isEmpty)
        #expect(bench.read("from/undo.txt") == "u" && bench.read("drive/undo.txt") == nil)

        let locked = try bench.write("l", "from/locked.txt")
        lchflags(locked.path, UInt32(UF_IMMUTABLE))
        #expect(await bench.transfer(.move, ["from/locked.txt"], to: drive).failures.count == 1)
        #expect(!bench.list("drive").contains("locked.txt"))

        #expect(DriveEjector.canEject(drive))
        #expect(!DriveEjector.canEject(URL(filePath: "/")))
        #expect(!DriveEjector.canEject(bench.from))
        try await DriveEjector.eject(drive)
        #expect(!DriveEjector.canEject(drive))
        #expect(bench.list("drive").isEmpty)
    }

    private func run(_ arguments: String...) -> Int32 {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}

struct FileChangesTests {
    @Test func newItemsGetFreeNames() throws {
        let bench = try Bench()
        defer { bench.remove() }
        for _ in 0..<2 {
            _ = try FileChanges.make(.folder, in: bench.to)
            _ = try FileChanges.make(.textDocument, in: bench.to)
        }
        #expect(bench.list("to") == ["New Text Document (2).txt", "New Text Document.txt", "New folder", "New folder (2)"])
        chmod(bench.to.path, 0o555)
        #expect(!FileTransfer.canChange(bench.to))
        #expect(throws: OperationProblem("You don’t have permission to change it.")) { try FileChanges.make(.folder, in: bench.to) }
    }

    @Test func renamingNeverOverwrites() throws {
        let bench = try Bench()
        defer { bench.remove() }
        let a = try bench.write("a", "from/a.txt")
        try bench.write("b", "from/b.txt")
        #expect(throws: OperationProblem("An item with that name already exists.")) { try FileChanges.rename(a, to: "b.txt") }
        #expect(throws: OperationProblem.self) { try FileChanges.rename(a, to: "x/y") }
        #expect(bench.read("from/b.txt") == "b")
        #expect(try FileChanges.rename(a, to: "A.txt").lastPathComponent == "A.txt")
        #expect(bench.list("from") == ["A.txt", "b.txt"])
    }

    @Test func deletedItemsGoToTheTrash() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let name = "\(UUID().uuidString).txt"
        let file = try bench.write("gone", "from/\(name)")
        #expect(await FileChanges.trash([file]).failures.isEmpty)
        #expect(bench.list("from").isEmpty)
        #expect(takeOutOfTrash(name) == "gone")
        #expect(await FileChanges.trash([file]).failures.map(\.name) == [name])
    }

    @MainActor @Test func aTextFileHasAppsToOpenIt() throws {
        let bench = try Bench()
        defer { bench.remove() }
        let apps = OpenWith.apps(for: try bench.write("a", "from/a.txt"))
        #expect(!apps.isEmpty)
        #expect(!apps.contains { $0.name.hasSuffix(".app") })
    }
}

struct FileUndoTests {
    private func undo(_ steps: [UndoStep]) async -> TransferResult { await FileUndo.run(steps, control: TransferControl()) }

    @Test func aMoveGoesBackWithTheFileItReplaced() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let name = "\(UUID().uuidString).txt"
        try bench.write("new", "from/\(name)")
        try bench.write("old", "to/\(name)")
        let moved = await bench.transfer(.move, ["from/\(name)"], choice: .replace)
        #expect(bench.read("to/\(name)") == "new")
        let result = await undo(moved.undo)
        #expect(result.failures.isEmpty)
        #expect(bench.read("from/\(name)") == "new")
        #expect(bench.read("to/\(name)") == "old")
    }

    @Test func aMergedFolderComesApartAgain() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("1", "from/sub/in/a.txt")
        try bench.write("2", "to/sub/b.txt")
        let moved = await bench.transfer(.move, ["from/sub"])
        #expect(bench.list("from").isEmpty)
        #expect(await undo(moved.undo).failures.isEmpty)
        #expect(bench.read("from/sub/in/a.txt") == "1")
        #expect(bench.list("to/sub") == ["b.txt"])
    }

    @Test func aCopyGoesToTheTrashAndTheSourceStays() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let name = "\(UUID().uuidString).txt"
        try bench.write("a", "from/\(name)")
        let copied = await bench.transfer(.copy, ["from/\(name)"])
        #expect(await undo(copied.undo).failures.isEmpty)
        #expect(bench.list("to").isEmpty)
        #expect(bench.read("from/\(name)") == "a")
        #expect(takeOutOfTrash(name) == "a")
    }

    @Test func deletedFilesComeBackAndNothingIsOverwritten() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let name = "\(UUID().uuidString).txt"
        let file = try bench.write("mine", "from/\(name)")
        let steps = await FileChanges.trash([file]).undo
        try bench.write("other", "from/\(name)")
        #expect(await undo(steps).failures.map(\.name) == [name])
        #expect(bench.read("from/\(name)") == "other")
        try FileManager.default.removeItem(at: file)
        #expect(await undo(steps).made.map(\.path) == [file.path])
        #expect(bench.read("from/\(name)") == "mine")
    }

    @Test func aFolderThatIsGoneIsExplained() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        try bench.write("a", "from/a.txt")
        let moved = await bench.transfer(.move, ["from/a.txt"])
        try FileManager.default.removeItem(at: bench.from)
        #expect(await undo(moved.undo).failures == [OperationFailure(name: "a.txt", reason: "The folder it came from no longer exists.")])
        #expect(bench.read("to/a.txt") == "a")
    }
}

struct AppBundleTests {
    private func alias(to target: URL, in bench: Bench) throws -> URL {
        let link = bench.root.appending(path: "link \(target.lastPathComponent)")
        try URL.writeBookmarkData(target.bookmarkData(options: .suitableForBookmarkFile), to: link)
        return link
    }

    @Test func findsAnAppDirectlyOrThroughAnAlias() throws {
        let bench = try Bench()
        defer { bench.remove() }
        let calculator = URL(filePath: "/System/Applications/Calculator.app")
        #expect(AppBundle(calculator)?.bundleID == "com.apple.calculator")
        let linked = try AppBundle(alias(to: calculator, in: bench))
        #expect(linked?.url.path == calculator.path)
    }

    @Test func otherItemsAreNotApps() throws {
        let bench = try Bench()
        defer { bench.remove() }
        #expect(AppBundle(bench.from) == nil)
        #expect(try AppBundle(bench.write("text", "from/fake.app")) == nil)
    }

    @Test func anAliasToAFolderLeadsThere() throws {
        let bench = try Bench()
        defer { bench.remove() }
        #expect(try FileLink.folder(of: alias(to: bench.to, in: bench))?.resolvingSymlinksInPath().path == bench.to.resolvingSymlinksInPath().path)
        #expect(FileLink.folder(of: bench.to) == nil)
        #expect(try FileLink.folder(of: alias(to: URL(filePath: "/System/Applications/Calculator.app"), in: bench)) == nil)
    }
}

struct RecycleBinTests {
    @Test func aFolderWithOnlyFinderSettingsIsEmpty() throws {
        let bench = try Bench()
        defer { bench.remove() }
        #expect(RecycleBin.isEmpty(bench.from))
        try bench.write("", "from/.DS_Store")
        #expect(RecycleBin.isEmpty(bench.from))
        try bench.write("", "from/old.txt")
        #expect(!RecycleBin.isEmpty(bench.from))
    }

    @Test func onlyItemsInTheBinAreErased() async throws {
        let bench = try Bench()
        defer { bench.remove() }
        let old = try bench.write("", "from/folder/old.txt"), mine = try bench.write("", "to/mine.txt")
        let sneaky = bench.from.appending(path: "../to/mine.txt")
        let failures = await FileChanges.erase([old.deletingLastPathComponent(), mine, sneaky, bench.from], in: bench.from)
        #expect(failures.count == 3)
        #expect(bench.list("from").isEmpty && bench.list("to") == ["mine.txt"])
    }

    @Test func knowsWhatIsInTheBin() {
        #expect(RecycleBin.contains(RecycleBin.folder.appending(path: "a/b.txt")))
        #expect(!RecycleBin.contains(RecycleBin.folder))
        #expect(!RecycleBin.contains(RecycleBin.folder.appending(path: "../Documents")))
    }

    @Test func aRefusalSaysWhereToAllowIt() {
        #expect(RecycleBin.reason("execution error: Not authorised to send Apple events to Finder. (-1743)").contains("Automation"))
    }
}
