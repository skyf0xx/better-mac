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

    @Test func anOpenWindowIsRememberedUntilItIsClosed() {
        let directory = FileManager.default.temporaryDirectory.appending(path: "setup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let state = SetupState(settings: SettingsStore(directory: directory))
        #expect(!state.isUnfinished)
        state.isUnfinished = true
        #expect(state.isUnfinished)
        state.isUnfinished = false
        #expect(!state.isUnfinished)
    }

    @Test func theFeaturesAreOfferedOncePerInstall() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "setup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let state = SetupState(settings: SettingsStore(directory: directory))
        #expect(state.takeFeaturesOffer())
        #expect(!state.takeFeaturesOffer())
        try state.forget()
        #expect(state.takeFeaturesOffer())
    }

    @Test func screenRecordingIsAskedForLast() {
        let model = SetupModel()
        model.wasConfigured = true
        #expect(!model.offersScreenRecording)
        model.granted = [.accessibility]
        #expect(!model.offersScreenRecording)
        model.askedForFolders = true
        #expect(model.offersScreenRecording)
    }
}
