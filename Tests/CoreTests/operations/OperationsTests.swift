import Foundation
import Testing
@testable import DeskCore

struct FileNamesTests {
    private func taken(_ names: String...) -> (String) -> Bool { { names.contains($0) } }

    @Test func copiesAreNamedAsInWindows() {
        #expect(FileNames.copy(of: "Report.docx", isFolder: false, isTaken: taken()) == "Report - Copy.docx")
        #expect(FileNames.copy(of: "Report.docx", isFolder: false, isTaken: taken("Report - Copy.docx")) == "Report - Copy (2).docx")
        #expect(FileNames.copy(of: "v1.2", isFolder: true, isTaken: taken()) == "v1.2 - Copy")
    }

    @Test func aTakenNameGetsTheNextNumber() {
        #expect(FileNames.free("a.txt", isFolder: false, isTaken: taken()) == "a.txt")
        #expect(FileNames.free("a.txt", isFolder: false, isTaken: taken("a.txt", "a (2).txt")) == "a (3).txt")
        #expect(FileNames.free("New folder", isFolder: true, isTaken: taken("New folder")) == "New folder (2)")
    }

    @Test(arguments: [("a.txt", false, "a"), (".zshrc", false, ".zshrc"), ("a.b.c", false, "a.b"), ("a.b", true, "a.b"), ("odd.", false, "odd.")])
    func theStemLeavesOutTheExtension(name: String, isFolder: Bool, stem: String) {
        #expect(FileNames.stem(of: name, isFolder: isFolder) == stem)
    }

    @Test func refusesNamesMacOSCannotStore() {
        for name in ["", "  ", ".", "..", "a/b", String(repeating: "é", count: 128)] { #expect(FileNames.problem(with: name) != nil) }
        for name in ["a", ".hidden", "a:b", String(repeating: "a", count: 255)] { #expect(FileNames.problem(with: name) == nil) }
    }
}

struct DropRuleTests {
    private let folder = URL(filePath: "/x/target")
    private let file = URL(filePath: "/x/a.txt")

    private func kind(_ rule: DropRule, _ sources: [URL]? = nil, sameDrive: Bool = true) -> TransferKind? {
        rule.kind(sources: sources ?? [file], folder: folder, isSameDrive: sameDrive)
    }

    @Test func movesOnOneDriveAndCopiesBetweenDrives() {
        let rule = DropRule(allowsCopy: true, allowsMove: true)
        #expect(kind(rule) == .move)
        #expect(kind(rule, sameDrive: false) == .copy)
    }

    @Test func modifiersDecide() {
        #expect(kind(DropRule(allowsCopy: true, allowsMove: true, holdsOption: true)) == .copy)
        #expect(kind(DropRule(allowsCopy: true, allowsMove: true, holdsCommand: true), sameDrive: false) == .move)
    }

    @Test func neverDoesMoreThanTheSourceAllows() {
        #expect(kind(DropRule(allowsCopy: true, allowsMove: false)) == .copy)
        #expect(kind(DropRule(allowsCopy: false, allowsMove: true, holdsOption: true)) == nil)
    }

    @Test func aFolderCannotGoIntoItself() {
        let rule = DropRule(allowsCopy: true, allowsMove: true, holdsOption: true)
        #expect(kind(rule, [folder]) == nil)
        #expect(kind(rule, [URL(filePath: "/x")]) == nil)
        #expect(kind(rule, [URL(filePath: "/x/tar")]) == .copy)
    }

    @Test func droppingWhereItAlreadyIsDoesNothingUnlessCopying() {
        let inside = [folder.appending(path: "b.txt")]
        #expect(kind(DropRule(allowsCopy: true, allowsMove: true), inside) == nil)
        #expect(kind(DropRule(allowsCopy: true, allowsMove: true, holdsOption: true), inside) == .copy)
    }
}

struct TransferProgressTests {
    @Test func estimatesFromTheSpeedSoFar() {
        #expect(TransferProgress(done: 50, total: 100, elapsed: 10).share == 0.5)
        #expect(TransferProgress(done: 50, total: 100, elapsed: 10).remainingText == "About 10 seconds")
        #expect(TransferProgress(done: 10, total: 100, elapsed: 10).remainingText == "About 2 minutes")
        #expect(TransferProgress(done: 1, total: 1000, elapsed: 10).remainingText == "About 3 hours")
    }

    @Test func saysNothingTooEarly() {
        #expect(TransferProgress(done: 50, total: 100, elapsed: 1).remaining == nil)
        #expect(TransferProgress(done: 0, total: 100, elapsed: 9).remaining == nil)
        #expect(TransferProgress().share == 0)
    }

    @Test func aFileThatGrewDoesNotPassTheEnd() {
        #expect(TransferProgress(done: 200, total: 100, elapsed: 9).share == 1)
    }
}

struct OperationTextTests {
    @Test func namesWhatFailed() {
        let one = OperationText.failure("moved", [OperationFailure(name: "a", reason: "It is locked.")])
        #expect(one.title == "“a” couldn’t be moved")
        #expect(one.detail == "It is locked.")
        let many = OperationText.failure("moved", (0..<7).map { OperationFailure(name: "\($0)", reason: "No.") })
        #expect(many.title == "7 items couldn’t be moved")
        #expect(many.detail.hasSuffix("4: No.\nAnd 2 more."))
    }

    @Test func describesTheWork() {
        #expect(OperationText.progress(.copy, count: 1, folder: "X") == "Copying 1 item to “X”")
        #expect(OperationText.clash(names: ["a"], folder: "X") == "“X” already has a file named “a”")
        #expect(OperationText.clash(names: ["a", "b"], folder: "X") == "“X” already has 2 files with the same names")
    }
}
