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
