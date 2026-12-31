import Foundation
import Testing
@testable import DeskCore

private func url(_ path: String) -> URL { URL(filePath: path) }
private func file(_ name: String, size: Int64? = nil, day: Double = 0, kind: String = "", folder: Bool = false, hidden: Bool = false) -> FolderItem {
    FolderItem(
        url: url("/x/\(name)"), name: name, isFolder: folder, isHidden: hidden, size: size,
        modified: Date(timeIntervalSince1970: day * 86400), kind: kind
    )
}

struct FolderSortTests {
    private let items = [
        file("file 10", size: 5, day: 3, kind: "Text"), file("b", day: 1, folder: true),
        file("file 2", size: 90, day: 2, kind: "Image"), file("A", day: 9, folder: true),
    ]

    @Test func foldersComeFirstAndNumbersSortNaturally() {
        #expect(FolderSort().sorted(items).map(\.name) == ["A", "b", "file 2", "file 10"])
        #expect(FolderSort(.name, isAscending: false).sorted(items).map(\.name) == ["b", "A", "file 10", "file 2"])
    }

    @Test func sortsByEveryColumn() {
        #expect(FolderSort(.size).sorted(items).map(\.name) == ["A", "b", "file 10", "file 2"])
        #expect(FolderSort(.modified, isAscending: false).sorted(items).map(\.name) == ["A", "b", "file 10", "file 2"])
        #expect(FolderSort(.kind).sorted(items).map(\.name) == ["A", "b", "file 2", "file 10"])
    }

    @Test func choosingAColumnTwiceReversesIt() {
        var sort = FolderSort()
        sort.choose(.size)
        #expect(sort == FolderSort(.size, isAscending: false))
        sort.choose(.size)
        #expect(sort == FolderSort(.size, isAscending: true))
    }
}

struct BrowserHistoryTests {
    private func at(_ path: String) -> ExplorerLocation { .at(url(path)) }

    @Test func goesBackAndForward() {
        var history = BrowserHistory(.home)
        history.visit(at("/b"))
        history.visit(at("/c"))
        history.goBack()
        history.goBack()
        #expect(history.current == .home)
        #expect(!history.canGoBack)
        history.goForward()
        #expect(history.current == at("/b"))
    }

    @Test func aNewVisitDropsTheForwardLocations() {
        var history = BrowserHistory(at("/a"))
        history.visit(at("/b"))
        history.goBack()
        history.visit(at("/c"))
        #expect(!history.canGoForward)
        history.visit(at("/c/"))
        history.goBack()
        #expect(history.current == at("/a"))
    }
}

struct ExplorerLocationTests {
    private let drives = [url("/"), url("/Volumes/USB")]

    @Test func theTrailStartsAtThisMac() {
        #expect(ExplorerLocation.at(url("/Volumes/USB/a")).breadcrumbs(drives: drives) == [.thisMac, .at(url("/Volumes/USB")), .at(url("/Volumes/USB/a"))])
        #expect(ExplorerLocation.home.breadcrumbs(drives: drives) == [.home])
    }

    @Test func upLeadsToThisMac() {
        #expect(ExplorerLocation.at(url("/Users/me")).parent(drives: drives) == .at(url("/Users")))
        #expect(ExplorerLocation.at(url("/Volumes/USB")).parent(drives: drives) == .thisMac)
        #expect(ExplorerLocation.thisMac.parent(drives: drives) == nil)
    }
}

struct FileDetailsTests {
    @Test func typesReadLikeWindows() {
        #expect(FileDetails.type(fileExtension: "TXT") == "Text Document")
        #expect(FileDetails.type(fileExtension: "swift") == "SWIFT File")
        #expect(FileDetails.type(fileExtension: "") == "File")
    }

    @Test func sizesReadLikeWindows() {
        #expect(FileDetails.columnSize(0) == "0 KB")
        #expect(FileDetails.columnSize(1) == "1 KB")
        #expect(FileDetails.columnSize(2048) == "2 KB")
        #expect(FileDetails.shortSize(10) == "10 bytes")
        #expect(FileDetails.shortSize(2048) == "2.00 KB")
        #expect(FileDetails.shortSize(1_610_612_736) == "1.50 GB")
    }
}

struct FolderPathTests {
    private let drives = [url("/"), url("/Volumes/USB")]

    @Test func breadcrumbsStartAtTheDrive() {
        #expect(FolderPath.breadcrumbs(to: url("/Users/me"), drives: drives).map(\.path) == ["/", "/Users", "/Users/me"])
        #expect(FolderPath.breadcrumbs(to: url("/Volumes/USB/a"), drives: drives).map(\.path) == ["/Volumes/USB", "/Volumes/USB/a"])
        #expect(FolderPath.breadcrumbs(to: url("/"), drives: drives).map(\.path) == ["/"])
    }

    @Test func upStopsAtTheTopOfADrive() {
        #expect(FolderPath.parent(of: url("/Users/me"), drives: drives)?.path == "/Users")
        #expect(FolderPath.parent(of: url("/Volumes/USB"), drives: drives) == nil)
        #expect(FolderPath.parent(of: url("/"), drives: drives) == nil)
    }

    @Test func similarNamesAreNotInside() {
        #expect(FolderPath.contains(url("/a/b"), in: url("/a")))
        #expect(!FolderPath.contains(url("/ab"), in: url("/a")))
    }
}

struct FolderFallbackTests {
    @Test func aRemovedDriveGoesHome() {
        let fallback = FolderFallback(missing: url("/Volumes/USB/a"), drives: [url("/"), url("/Volumes/USB")], connected: [url("/")]) { _ in true }
        #expect(fallback == .home(driveName: "USB"))
    }

    @Test func aDeletedFolderGoesToTheNearestParent() {
        let fallback = FolderFallback(missing: url("/a/b/c"), drives: [url("/")], connected: [url("/")]) { $0.path == "/a" }
        guard case .parent(let parent) = fallback else { Issue.record("expected a parent"); return }
        #expect(parent.path == "/a")
    }
}

struct ExplorerStateTests {
    @Test func hiddenFilesShowOnlyWhenAsked() {
        var options = FolderViewOptions()
        let items = [file("a"), file(".b", hidden: true)]
        #expect(options.arranged(items).map(\.name) == ["a"])
        options.showsHidden = true
        #expect(options.arranged(items).count == 2)
    }

    @Test func quickAccessStartsStandardAndSurvivesSaving() throws {
        let standard = [url("/a"), url("/b")]
        var state = ExplorerState()
        #expect(state.quickAccess(standard: standard) == standard)
        state.setPinned(true, url("/c"), standard: standard)
        state.setPinned(true, url("/c"), standard: standard)
        state.setPinned(false, url("/a"), standard: standard)
        state.location = .thisMac
        let saved = try JSONDecoder().decode(ExplorerState.self, from: JSONEncoder().encode(state))
        #expect(saved == state)
        #expect(saved.quickAccess(standard: standard).map(\.path) == ["/b", "/c"])
    }

    @Test func pinnedFoldersMoveIntoTheChosenGap() {
        let standard = [url("/a"), url("/b"), url("/c")]
        func moved(_ path: String, to index: Int) -> [String] {
            var state = ExplorerState()
            state.movePinned(url(path), to: index, standard: standard)
            return state.quickAccess(standard: standard).map(\.path)
        }
        #expect(moved("/a", to: 3) == ["/b", "/c", "/a"])
        #expect(moved("/a", to: 2) == ["/b", "/a", "/c"])
        #expect(moved("/c", to: 0) == ["/c", "/a", "/b"])
        #expect(moved("/b", to: 2) == ["/a", "/b", "/c"])
        #expect(moved("/x", to: 0) == ["/a", "/b", "/c"])
    }

    @Test func aDropInPlaceLeavesQuickAccessStandard() {
        var state = ExplorerState()
        state.movePinned(url("/a"), to: 1, standard: [url("/a"), url("/b")])
        #expect(state == ExplorerState())
    }
}
