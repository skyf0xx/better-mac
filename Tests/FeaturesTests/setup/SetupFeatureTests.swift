import DeskRuntime
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct SetupStateTests {
    @Test func configuringIsRememberedUntilUninstalled() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "setup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = SettingsStore(directory: directory)
        let state = SetupState(settings: settings)
        try state.markConfigured()
        #expect(try settings.load(Bool.self, for: "setup-done") == true)
        try state.forget()
        #expect(try settings.load(Bool.self, for: "setup-done") == nil)
    }
}
