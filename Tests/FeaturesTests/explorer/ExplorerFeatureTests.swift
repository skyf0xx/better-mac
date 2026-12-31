import DeskCore
import DeskRuntime
import DeskSystem
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct ExplorerStoreTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "store-\(UUID().uuidString)")

    private func store() throws -> ExplorerStore {
        try ExplorerStore(settings: SettingsStore(directory: directory), standard: [URL(filePath: "/usr")])
    }

    @Test func theLastPlaceAndViewSurviveARestart() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(try store().startLocation == .home)
        var options = FolderViewOptions()
        options.mode = .icons
        try store().remember(.at(URL(filePath: "/usr")), options: options)
        let reloaded = try store()
        #expect(reloaded.startLocation == .at(URL(filePath: "/usr")))
        #expect(reloaded.options.mode == .icons)
        reloaded.remember(.at(URL(filePath: "/no/such/folder")), options: options)
        #expect(reloaded.startLocation == .home)
    }

    @Test func quickAccessChangesAreReported() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try store()
        var changes = 0
        store.onQuickAccessChange = { changes += 1 }
        #expect(store.isPinned(URL(filePath: "/usr")))
        store.setPinned(false, URL(filePath: "/usr"))
        store.setPinned(true, URL(filePath: "/bin"))
        #expect(try self.store().quickAccess.map(\.path) == ["/bin"])
        #expect(changes == 2)
    }
}

@MainActor
struct TypedAddressTests {
    @Test func understandsPlacesFoldersAndFiles() {
        #expect(TypedAddress("this mac") == .location(.thisMac))
        #expect(TypedAddress(" ~ ") == .location(.at(.homeDirectory)))
        #expect(TypedAddress("/usr/") == .location(.at(URL(filePath: "/usr"))))
        #expect(TypedAddress("/bin/ls") == .file(URL(filePath: "/bin/ls")))
        #expect(TypedAddress("/no/such") == .unknown)
        #expect(TypedAddress("nonsense") == .unknown)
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
