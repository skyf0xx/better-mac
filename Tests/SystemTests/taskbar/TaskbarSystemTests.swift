import AppKit
import ApplicationServices
import DeskCore
import Testing
@testable import DeskSystem

struct UnlistedWindowsTests {
    private let a = WindowID(1), b = WindowID(2)

    /// What an app answers just after the Mac wakes.
    @Test func anEmptyListHidesNothing() {
        var unlisted = UnlistedWindows()
        unlisted.update(listed: [], current: [a], elsewhere: [b])
        #expect(unlisted.ids.isEmpty)
    }

    @Test func aListFromTheSpaceJustLeftHidesNothing() {
        var unlisted = UnlistedWindows()
        unlisted.update(listed: [a], current: [b], elsewhere: [a])
        #expect(unlisted.ids.isEmpty)
    }

    @Test func aBackgroundTabStaysHiddenOnAnotherSpaceUntilItIsListed() {
        var unlisted = UnlistedWindows()
        unlisted.update(listed: [a], current: [a, b], elsewhere: [])
        #expect(unlisted.ids == [b])
        unlisted.update(listed: [], current: [], elsewhere: [a, b])
        #expect(unlisted.ids == [b])
        unlisted.update(listed: [b], current: [a, b], elsewhere: [])
        #expect(unlisted.ids == [a])
        unlisted.update(listed: [b], current: [b], elsewhere: [])
        #expect(unlisted.ids.isEmpty)
    }
}

struct WindowSearchesTests {
    private let window = WindowID(1)
    private let start = ContinuousClock.now

    @Test func triesAFailedSearchAgainAfterAWait() {
        var searches = WindowSearches()
        #expect(searches.due([window], at: start) == [window])
        searches.record([window], missing: [window], at: start)
        #expect(searches.due([window], at: start).isEmpty)
        #expect(searches.due([window], at: start + WindowSearches.wait) == [window])
    }

    @Test func givesUpAfterTheLimit() {
        var searches = WindowSearches()
        for _ in 0..<WindowSearches.limit { searches.record([window], missing: [window], at: start) }
        #expect(searches.due([window], at: start + WindowSearches.wait).isEmpty)
    }

    @Test func forgetsAWindowThatNeedsNoSearch() {
        var searches = WindowSearches()
        searches.record([window], missing: [window], at: start)
        searches.record([], missing: [], at: start)
        #expect(searches.due([window], at: start) == [window])
    }
}

@MainActor
@Suite(.serialized, .enabled(if: AXIsProcessTrusted()))
struct LiveCatalogTests {
    private func wait(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<40 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    /// The Dock settings are only read here. Changing them would restart the user's Dock on every test run.
    @Test func readsDockSettings() {
        #expect(DockControl.current().autohide != nil || DockControl.current().autohideDelay == nil)
    }

    @Test func anAppThatCannotBeWatchedIsReported() {
        #expect(AppObserver(pid: 99_999_999) {} == nil)
    }

    @Test func runsWhileAnyoneIsSubscribed() {
        let catalog = WindowCatalog()
        var first = 0, second = 0
        let one = catalog.subscribe { first += 1 }
        let two = catalog.subscribe { second += 1 }
        #expect(first == 1)
        #expect(second == 1)
        let open = catalog.windows.count
        catalog.unsubscribe(one)
        #expect(catalog.windows.count == open)
        catalog.unsubscribe(two)
        #expect(catalog.windows.isEmpty)
    }

    @Test func listsWindowsWithoutDuplicates() async {
        let catalog = WindowCatalog()
        let began = ContinuousClock.now
        catalog.start()
        let took = ContinuousClock.now - began
        defer { catalog.stop() }
        let ids = catalog.windows.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(took < .seconds(5))
        print("CATALOG \(ids.count) windows in \(took)")
        let elsewhere = ids.filter { !WindowServer.isAssigned($0.number, to: WindowServer.currentSpaces) }
        print("CATALOG on other Spaces: \(elsewhere.count)")
        for item in Dictionary(grouping: catalog.windows, by: \.item) {
            print("CATALOG \(item.key.bundleID) profile: \(item.key.profile != nil) windows: \(item.value.count)")
        }
    }
}

@MainActor
struct FullScreenSpaceTests {
    private func display(_ name: String, type: Int) -> [String: Any] {
        ["Display Identifier": name, "Current Space": ["type": type]]
    }

    @Test func onlyTheMainDisplayCounts() {
        #expect(FullScreenSpace.isFullScreen([display("Main", type: 4)], mainDisplay: nil))
        #expect(!FullScreenSpace.isFullScreen([display("Main", type: 0)], mainDisplay: nil))
        #expect(!FullScreenSpace.isFullScreen([display("A", type: 0), display("B", type: 4)], mainDisplay: "A"))
        #expect(FullScreenSpace.isFullScreen([display("A", type: 0), display("B", type: 4)], mainDisplay: "B"))
    }

    @Test func aWindowOverTheWholeDisplayCountsButAMaximisedOneDoesNot() {
        let main = Display(
            frame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            visible: CGRect(x: 0, y: 40, width: 1800, height: 1129), isMain: true
        )
        #expect(FullScreenSpace.coversMainDisplay(main.frame, displays: [main]))
        #expect(!FullScreenSpace.coversMainDisplay(main.visible, displays: [main]))
        #expect(!FullScreenSpace.coversMainDisplay(nil, displays: [main]))
    }
}

@MainActor
struct DesktopsTests {
    private func space(_ id: String, _ number: Int, type: Int = 0) -> [String: Any] {
        ["uuid": id, "id64": number, "type": type]
    }

    @Test func listsDesktopsWithoutFullScreenSpaces() {
        let spaces = [space("", 1), space("full", 7, type: 4), space("b", 5)]
        let onDesktop: [String: Any] = ["Display Identifier": "Main", "Current Space": spaces[2], "Spaces": spaces]
        #expect(Desktops.list([onDesktop], mainDisplay: nil) == DesktopList(ids: ["", "b"], current: "b"))
        let inFullScreen: [String: Any] = ["Display Identifier": "Main", "Current Space": spaces[1], "Spaces": spaces]
        #expect(Desktops.list([inFullScreen], mainDisplay: nil).current == nil)
    }

    /// Uses preferences of its own, so the user's assignments stay as they are.
    @Test func savingOneAppKeepsTheOthers() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let domain = folder.appending(path: "pins").path
        let key = "app-bindings" as CFString
        try Desktops.save(.all, for: "com.example.Mail", domain: domain)
        try Desktops.save(.all, for: "com.example.Notes", domain: domain)
        #expect(Desktops.pin(of: "com.example.mail", domain: domain) == .all)
        try Desktops.save(.none, for: "com.example.Mail", domain: domain)
        #expect(Desktops.pin(of: "com.example.Mail", domain: domain) == .none)
        #expect(Desktops.pin(of: "com.example.Notes", domain: domain) == .all)

        CFPreferencesSetAppValue(key, ["unknown": 1] as CFDictionary, domain as CFString)
        #expect(throws: Desktops.Failure.self) { try Desktops.save(.all, for: "com.example.Mail", domain: domain) }
    }
}

@MainActor
struct WindowPicturesTests {
    @Test func aWindowThatIsGoneHasNoFullSizePicture() async {
        #expect(await WindowPictures().fullSize(of: WindowID(.max)) == nil)
    }
}
