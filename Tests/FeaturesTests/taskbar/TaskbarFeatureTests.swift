import DeskCore
import DeskRuntime
import DeskSystem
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

@MainActor
struct TaskbarPinsTests {
    @Test func anotherProcessSeesTheChangeInTheSavedFile() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "pins-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let safari = TaskbarItemID(bundleID: "com.apple.Safari")
        let mail = TaskbarItemID(bundleID: "com.apple.mail")
        let mine = TaskbarPins(settings: SettingsStore(directory: directory))
        let other = TaskbarPins(settings: SettingsStore(directory: directory))
        try mine.setPinned(true, safari)
        try other.setPinned(true, mail)
        #expect(try mine.load() == [safari, mail])
        try other.setPinned(false, safari)
        #expect(try mine.load() == [mail])
    }

    @Test func aFirstInstallPutsItsAppsFirstAndAnotherKeepsTheOrder() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "pins-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let ids = ["apps", "explorer", "mail"].map { TaskbarItemID(bundleID: $0) }
        let pins = TaskbarPins(settings: SettingsStore(directory: directory))
        try pins.setPinned(true, ids[2])
        try pins.pinFirst([ids[0], ids[1]])
        #expect(try pins.load() == ids)
        try pins.save([ids[2], ids[1], ids[0]])
        try pins.pinFirst([ids[0], ids[1]])
        #expect(try pins.load() == [ids[2], ids[1], ids[0]])
    }
}

@MainActor
struct DesktopPinsTests {
    /// The browser is made up, so the user's own assignments stay as they are.
    @Test func eachProfileKeepsItsOwnDesktop() throws {
        let desktops = Desktops.list().ids
        guard let first = desktops.first, let last = desktops.last else { return }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pins = DesktopPins(settings: SettingsStore(directory: folder))
        let work = TaskbarItemID(bundleID: "local.macdesktop.tests.browser", profile: "Work")
        let home = TaskbarItemID(bundleID: "local.macdesktop.tests.browser", profile: "Home")
        try pins.set(.only(first), for: work)
        try pins.set(.only(last), for: home)
        #expect(pins.profileDesktop(of: work) == first)
        #expect(pins.profileDesktop(of: home) == last)
        try pins.set(.none, for: work)
        #expect(pins.profileDesktop(of: work) == nil)
        #expect(pins.profileDesktop(of: home) == last)
        try pins.set(.only("removed"), for: work)
        #expect(pins.profileDesktop(of: work) == nil)
    }
}

@MainActor
struct PeekPanelTests {
    @Test func aWindowFrameIsMeasuredFromTheBottomForAppKit() {
        let frame = CGRect(x: 100, y: 40, width: 800, height: 600)
        #expect(PeekPanel.flipped(frame, mainHeight: 1000) == CGRect(x: 100, y: 360, width: 800, height: 600))
    }
}

@MainActor
struct TaskbarPanelTests {
    @Test func aConcealedBarIsInvisibleAndLetsClicksThrough() {
        let panel = TaskbarPanel(model: TaskbarModel())
        panel.isConcealed = true
        #expect(panel.alphaValue == 0)
        #expect(panel.ignoresMouseEvents)
        panel.isConcealed = false
        #expect(panel.alphaValue == 1)
        #expect(!panel.ignoresMouseEvents)
    }
}

@MainActor
struct PreviewPageTests {
    private let item = TaskbarItemID(bundleID: "app")

    private func cards(_ numbers: [UInt32]) -> [PreviewModel.Card] {
        numbers.map {
            PreviewModel.Card(window: TaskbarWindow(id: WindowID($0), item: item, title: "", isMinimised: false), picture: .loading)
        }
    }

    @Test func aCardStaysUnderThePointerWhenOneCloses() {
        let page = PreviewModel.Page(item: item, name: "App", cards: cards([1, 2, 3]))
        let middle = page.replacing(cards([1, 3]))
        #expect(middle.lead == 0 && middle.places == 3)
        let last = page.replacing(cards([1, 2]))
        #expect(last.lead == 1 && last.places == 3)
        let lastAgain = last.replacing(cards([1]))
        #expect(lastAgain.lead == 2 && lastAgain.places == 3)
    }

    @Test func aNewCardTakesAnEmptyPlaceFirst() {
        let page = PreviewModel.Page(item: item, name: "App", cards: cards([1, 2])).replacing(cards([1]))
        let filled = page.replacing(cards([1, 4]))
        #expect(filled.lead == 0 && filled.places == 2)
        #expect(filled.replacing(cards([1, 4, 5])).places == 3)
    }
}
