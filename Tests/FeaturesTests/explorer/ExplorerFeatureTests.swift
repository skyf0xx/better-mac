import AppKit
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
        let store = try store()
        store.remember(.at(URL(filePath: "/usr")))
        store.setOptions(options, for: .at(URL(filePath: "/usr")))
        let reloaded = try self.store()
        #expect(reloaded.startLocation == .at(URL(filePath: "/usr")))
        #expect(reloaded.options(for: .at(URL(filePath: "/usr"))).mode == .icons)
        reloaded.remember(.at(URL(filePath: "/no/such/folder")))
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

extension ExplorerStoreTests {
    @Test func aMovedPinKeepsItsPlaceAfterARestart() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try store()
        store.setPinned(true, URL(filePath: "/bin"))
        var changes = 0
        store.onQuickAccessChange = { changes += 1 }
        store.movePinned(URL(filePath: "/bin"), to: 0)
        #expect(try self.store().quickAccess.map(\.path) == ["/bin", "/usr"])
        #expect(changes == 1)
        store.movePinned(URL(filePath: "/bin"), to: 1)
        #expect(changes == 1)
    }
}

extension ExplorerStoreTests {
    @Test func theTextSizeStepsStopsAtTheEndsAndSurvivesARestart() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try store()
        #expect(ExplorerText.shared.size == .medium)
        var changes = 0
        store.onTextSizeChange = { changes += 1 }
        for _ in 0..<5 { store.stepTextSize(by: 1) }
        #expect(ExplorerText.shared.size == .extraLarge)
        #expect(changes == 2)
        ExplorerText.shared.size = .small
        _ = try self.store()
        #expect(ExplorerText.shared.size == .extraLarge)
        store.setTextSize(.medium)
    }
}

extension ExplorerStoreTests {
    @Test func aPaneShowsEachFolderTheWayItWasSet() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try store()
        let events = PaneController.Events(changed: { _ in }, focused: { _ in }, openInNewTab: { _ in }, menu: { _ in NSMenu() })
        func pane(_ path: String) -> PaneController {
            let pane = PaneController(location: .at(URL(filePath: path)), store: store, pictures: FilePictures(), events: events)
            pane.loadViewIfNeeded()
            return pane
        }
        let first = pane("/usr")
        first.changeOptions { $0.mode = .icons }
        #expect(first.content is FolderIconView)
        first.go(to: .at(URL(filePath: "/usr/lib")))
        #expect(first.content is FolderListView)
        first.goBack()
        #expect(first.content is FolderIconView)
        first.go(to: .home)
        first.goBack()
        #expect(first.content is FolderIconView)
        #expect(pane("/usr").content is FolderIconView)
        let second = pane("/usr/lib")
        #expect(second.content is FolderListView)
        store.onViewsReplaced = { [first, second].forEach { $0.reloadOptions() } }
        store.setOptionsForAllFolders(first.options)
        #expect(second.content is FolderIconView)
        store.setOptionsForAllFolders(FolderViewOptions())
        #expect(first.content is FolderListView && second.content is FolderListView)
    }
}

extension ExplorerStoreTests {
    @Test func thePreviewPaneStaysOnAndKeepsItsWidthAfterARestart() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try store()
        #expect(!store.showsPreview)
        var changes = 0
        store.onPreviewToggle = { changes += 1 }
        store.togglePreview()
        store.setPreviewWidth(410)
        #expect(try self.store().showsPreview)
        #expect(try self.store().previewWidth == 410)
        store.togglePreview()
        #expect(try !self.store().showsPreview)
        #expect(changes == 2)
    }

    @Test func aWindowShowsAndHidesThePreviewPane() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try store()
        store.togglePreview()
        store.setPreviewWidth(410)
        let windows = ExplorerWindows(store: store)
        let window = ExplorerWindowController(location: .at(URL(filePath: "/usr")), store: store, pictures: FilePictures(), windows: windows)
        func pane(in view: NSView?) -> PreviewPane? {
            guard let view else { return nil }
            return view as? PreviewPane ?? view.subviews.lazy.compactMap(pane).first
        }
        window.window?.layoutIfNeeded()
        let shown = try #require(pane(in: window.window?.contentView))
        #expect(abs(shown.frame.width - 410) < 2)
        store.togglePreview()
        window.previewToggled()
        #expect(pane(in: window.window?.contentView) == nil)
        window.close()
    }
}

@MainActor
struct PreviewPaneTests {
    @Test func showsOneFileAndExplainsOtherSelections() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "preview-\(UUID().uuidString).txt")
        try Data("hello".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let pane = PreviewPane()
        #expect(pane.shownMessage == "Select a file to preview it.")
        pane.show(.item(FolderItem(url: file, name: "a.txt", isFolder: false)))
        for _ in 0..<100 where pane.shownFile == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(pane.shownFile?.path == file.path)
        #expect(pane.shownMessage == nil)
        pane.show(.several(3))
        #expect(pane.shownFile == nil)
        #expect(pane.shownMessage == "3 items selected.")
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
        var setting = DefaultFileManager.Setting(viewer: "other.manager")
    }

    @Test(arguments: [true, false]) func turningItOffPutsTheEarlierChoiceBackOrFinder(isInstalled: Bool) throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "switch-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let mac = Mac()
        func make() -> DefaultManagerSwitch {
            DefaultManagerSwitch(
                settings: SettingsStore(directory: directory), bundleID: "me",
                read: { mac.setting }, apply: { mac.setting = $0 }, isInstalled: { _ in isInstalled }
            )
        }
        try make().setOn(true)
        #expect(mac.setting.viewer == "me" && make().isOn)
        try make().setOn(false)
        #expect(mac.setting.viewer == (isInstalled ? "other.manager" : nil))
    }
}

@MainActor
struct RecycleBinLocationTests {
    @Test func theTrashIsCalledRecycleBin() {
        #expect(LocationNames.name(of: .at(RecycleBin.folder)) == "Recycle Bin")
        #expect(TypedAddress("recycle bin") == .location(.at(RecycleBin.folder)))
    }
}

@MainActor
struct ExplorerDateTests {
    @Test func namesTodayAndYesterdayByTheCalendarDay() throws {
        let calendar = Calendar.current
        let now = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 9)))
        func text(hoursAgo: Int) -> String {
            ExplorerFormat.date(now.addingTimeInterval(Double(hoursAgo) * -3600), now: now, calendar: calendar)
        }
        #expect(text(hoursAgo: 1).hasPrefix("Today at "))
        // Ten hours before nine in the morning is the evening before.
        #expect(text(hoursAgo: 10).hasPrefix("Yesterday at "))
        #expect(!text(hoursAgo: 48).contains(" at "))
    }
}
