import DeskCore
import DeskRuntime
import DeskSystem
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct ExplorerStoreTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "store-\(UUID().uuidString)")

    @Test func theLastFolderAndViewSurviveARestart() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        var options = FolderViewOptions()
        options.mode = .icons
        try ExplorerStore(settings: SettingsStore(directory: directory)).remember(folder: URL(filePath: "/usr"), options: options)
        let reloaded = try ExplorerStore(settings: SettingsStore(directory: directory))
        #expect(reloaded.startFolder.path == "/usr")
        #expect(reloaded.state.options.mode == .icons)
        reloaded.remember(folder: URL(filePath: "/no/such/folder"), options: options)
        #expect(reloaded.startFolder.path == URL.homeDirectory.path)
    }

    @Test func favouritesAreReported() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try ExplorerStore(settings: SettingsStore(directory: directory))
        var changes = 0
        store.onFavouritesChange = { changes += 1 }
        store.setFavourite(true, URL(filePath: "/usr"))
        #expect(store.isFavourite(URL(filePath: "/usr")))
        store.setFavourite(false, URL(filePath: "/usr"))
        #expect(!store.isFavourite(URL(filePath: "/usr")))
        #expect(changes == 2)
    }
}

@MainActor
struct DefaultManagerSwitchTests {
    private final class Mac {
        var setting = DefaultFileManager.Setting(viewer: "other.manager", folderApp: URL(filePath: "/Other.app"))
    }

    @Test func turningItOffPutsTheEarlierChoiceBack() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "switch-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let mac = Mac(), before = mac.setting
        func make() -> DefaultManagerSwitch {
            DefaultManagerSwitch(
                settings: SettingsStore(directory: directory), bundleID: "me", app: URL(filePath: "/Me.app"),
                read: { mac.setting }, apply: { mac.setting = $0 }
            )
        }
        try await make().setOn(true)
        #expect(mac.setting == DefaultFileManager.Setting(viewer: "me", folderApp: URL(filePath: "/Me.app")))
        #expect(make().isOn)
        try await make().setOn(false)
        #expect(mac.setting == before)
    }
}
