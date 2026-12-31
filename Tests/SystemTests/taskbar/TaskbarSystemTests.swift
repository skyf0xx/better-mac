import AppKit
import ApplicationServices
import DeskCore
import Testing
@testable import DeskSystem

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
