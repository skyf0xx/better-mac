import DeskRuntime
import Foundation
import Testing
@testable import DeskFeatures

struct SwitcherLayoutTests {
    private let screen = CGSize(width: 1800, height: 1169)

    @Test func aFewWindowsShareOneRowOfLargeCards() {
        let layout = SwitcherLayout(count: 4, screen: screen)
        #expect(layout.columns == 4)
        #expect(layout.cardWidth == 256)
    }

    @Test(arguments: [7, 20, 45, 60])
    func manyWindowsStillFit(count: Int) {
        let layout = SwitcherLayout(count: count, screen: screen)
        let rows = (count + layout.columns - 1) / layout.columns
        #expect(CGFloat(layout.columns) * (layout.cardWidth + SwitcherLayout.spacing) <= screen.width)
        #expect(CGFloat(rows) * (layout.cardHeight + SwitcherLayout.spacing) + 2 * SwitcherLayout.padding <= screen.height)
    }
}

@MainActor
struct SwitcherAppsTests {
    @Test func exclusionsSurviveARestart() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "switcher-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try SwitcherApps(settings: SettingsStore(directory: directory)).setExcluded(true, "a.app")
        let reloaded = try SwitcherApps(settings: SettingsStore(directory: directory))
        #expect(reloaded.exclusions.contains("a.app"))
        try reloaded.setExcluded(false, "a.app")
        #expect(try !SwitcherApps(settings: SettingsStore(directory: directory)).exclusions.contains("a.app"))
    }
}
