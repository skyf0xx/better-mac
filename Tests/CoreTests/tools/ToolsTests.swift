import Foundation
import Testing
@testable import DeskCore

struct NameFilterTests {
    @Test(arguments: [
        ("rep", "Annual Report.docx", true), ("report annual", "Annual Report.docx", true), ("cafe", "Café.txt", true),
        ("xyz", "Annual Report.docx", false), ("*.pdf", "a.PDF", true), ("*.pdf", "a.pdf.txt", false), ("a?c*", "abcdef", true),
        ("a?c", "abcd", false), ("*a*b*c", "xxaxxbxxbc", true), ("*", "anything", true),
    ])
    func findsNames(text: String, name: String, isFound: Bool) throws {
        #expect(try #require(NameFilter(text)).matches(name) == isFound)
    }

    @Test func nothingTypedSearchesForNothing() {
        #expect(NameFilter("") == nil)
        #expect(NameFilter("   ") == nil)
    }
}

struct ArchiveFileTests {
    private func file(_ name: String) -> URL { URL(filePath: "/x/\(name)") }

    @Test func recognisesArchivesByName() {
        for name in ["a.zip", "a.ZIP", "a.tar.gz", "a.tgz", "a.7z", "a.tar"] { #expect(ArchiveFile.isArchive(file(name))) }
        for name in ["a.txt", ".zip", "a.gz", "a.docx", "zip"] { #expect(!ArchiveFile.isArchive(file(name))) }
    }

    @Test func namesTheFolderAfterTheArchive() {
        #expect(ArchiveFile.folderName(for: file("My photos.tar.gz")) == "My photos")
        #expect(ArchiveFile.folderName(for: file("v1.2.zip")) == "v1.2")
    }

    @Test func marksPatternCharacters() {
        #expect(ArchiveFile.literalPattern("a[1]*?\\b") == "a\\[1\\]\\*\\?\\\\b")
    }
}

struct ArchiveIndexTests {
    private let archive = URL(filePath: "/x/a.zip")
    private let index = ArchiveIndex(listing: """
        #mtree
        ./src time=100.0 type=dir
        ./src/n\\303\\251\\040w.txt time=200.0 type=file size=6
        ./deep/er/file.bin time=300.0 type=file size=10
        ./src/.hidden time=1.0 type=file size=1
        ./src/._a.txt time=1.0 type=file size=99
        ./__MACOSX/src/x time=1.0 type=file size=99
        ./../out.txt time=1.0 type=file size=99
        ./top time=5.5 type=link
        """)

    private func names(_ folder: String) -> [String]? { index.items(in: archive, inside: folder)?.map(\.name).sorted() }

    @Test func buildsFoldersFromPaths() throws {
        #expect(names("") == ["deep", "src", "top"])
        #expect(names("deep") == ["er"])
        #expect(names("deep/er") == ["file.bin"])
        #expect(names("nowhere") == nil)
        let deep = try #require(index.items(in: archive, inside: "")?.first { $0.name == "deep" })
        #expect(deep.isFolder)
        #expect(deep.url.path == "/x/a.zip/deep")
    }

    @Test func readsNamesSizesAndDates() throws {
        #expect(names("src") == [".hidden", "né w.txt"])
        let file = try #require(index.items(in: archive, inside: "src")?.first { $0.name == "né w.txt" })
        #expect(file.size == 6)
        #expect(file.modified == Date(timeIntervalSince1970: 200))
        #expect(file.kind == "Text Document")
        #expect(index.totalSize == 17)
    }

    @Test func anEmptyListingIsEmpty() {
        #expect(ArchiveIndex(listing: "#mtree\n").isEmpty)
        #expect(!index.isEmpty)
    }
}

struct ArchiveLocationTests {
    private let archive = URL(filePath: "/x/a.zip")
    private let drives = [URL(filePath: "/")]

    @Test func leadsBackOutThroughItsFolders() {
        let location = ExplorerLocation.archive(archive, inside: "src/sub")
        #expect(location.breadcrumbs(drives: drives).suffix(4) == [
            .at(URL(filePath: "/x")), .archive(archive, inside: ""), .archive(archive, inside: "src"), location,
        ])
        #expect(location.parent(drives: drives) == .archive(archive, inside: "src"))
        #expect(ExplorerLocation.archive(archive, inside: "").parent(drives: drives) == .at(URL(filePath: "/x")))
        #expect(!location.isPage && location.folder == nil)
    }
}
