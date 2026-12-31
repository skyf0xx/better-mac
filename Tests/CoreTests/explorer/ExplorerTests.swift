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
    @Test func goesBackAndForward() {
        var history = BrowserHistory(url("/a"))
        history.visit(url("/b"))
        history.visit(url("/c"))
        history.goBack()
        history.goBack()
        #expect(history.current == url("/a"))
        #expect(!history.canGoBack)
        history.goForward()
        #expect(history.current == url("/b"))
    }

    @Test func aNewVisitDropsTheForwardFolders() {
        var history = BrowserHistory(url("/a"))
        history.visit(url("/b"))
        history.goBack()
        history.visit(url("/c"))
        #expect(!history.canGoForward)
        history.visit(url("/c"))
        history.goBack()
        #expect(history.current == url("/a"))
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

    @Test func favouritesAreKeptOnceAndSurviveSaving() throws {
        var state = ExplorerState()
        state.addFavourite(url("/a"))
        state.addFavourite(url("/a"))
        state.folder = url("/a")
        let saved = try JSONDecoder().decode(ExplorerState.self, from: JSONEncoder().encode(state))
        #expect(saved == state)
        #expect(saved.favourites.count == 1)
        state.removeFavourite(url("/a"))
        #expect(state.favourites.isEmpty)
    }
}
