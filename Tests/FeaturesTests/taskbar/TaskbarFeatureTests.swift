import DeskCore
import DeskRuntime
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct DockTakeoverTests {
    private final class FakeDock {
        var settings = DockSettings(autohide: false, autohideDelay: nil)
    }

    private let directory = FileManager.default.temporaryDirectory.appending(path: "dock-\(UUID().uuidString)")
    private let dock = FakeDock()

    private func takeover() -> DockTakeover {
        DockTakeover(settings: SettingsStore(directory: directory), read: { dock.settings }, apply: { dock.settings = $0 })
    }

    @Test func quittingRestoresTheUsersSettings() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let takeover = takeover()
        try takeover.hide()
        #expect(dock.settings == .hidden)
        takeover.restore()
        #expect(dock.settings == DockSettings(autohide: false, autohideDelay: nil))
    }

    @Test func aCrashDoesNotLoseTheUsersSettings() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try takeover().hide()
        let afterCrash = takeover()
        try afterCrash.hide()
        afterCrash.restore()
        #expect(dock.settings == DockSettings(autohide: false, autohideDelay: nil))
    }

    @Test func changesMadeBetweenRunsAreKept() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = takeover()
        try first.hide()
        first.restore()
        dock.settings.autohide = true
        let second = takeover()
        try second.hide()
        second.restore()
        #expect(dock.settings.autohide == true)
    }
}
