import DeskCore
import DeskRuntime
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct UpdatesFeatureTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "updates-\(UUID().uuidString)")
    private let release = Release(version: "1.22", download: URL(string: "https://github.com/skyf0xx/better-mac/")!)

    private func feature(installed: String) -> UpdatesFeature {
        let context = AppContext(host: .shell, events: EventTap(), settings: SettingsStore(directory: directory))
        return UpdatesFeature(context: context, installed: installed) { [release] in release }
    }

    @Test func theMenuOffersANewerRelease() async throws {
        let old = feature(installed: "1.21")
        #expect(old.menuItems().map(\.title) == ["Check for Updates…"])
        try await old.check()
        #expect(old.menuItems().map(\.title) == ["Download Update 1.22…"])
        let current = feature(installed: "1.22")
        #expect(try await current.check() == nil)
    }

    @Test func aVersionIsNewsOnce() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let feature = feature(installed: "1.21")
        #expect(feature.isNews(release))
        try SettingsStore(directory: directory).save("1.22", for: "announced-update")
        #expect(!feature.isNews(release))
    }
}
