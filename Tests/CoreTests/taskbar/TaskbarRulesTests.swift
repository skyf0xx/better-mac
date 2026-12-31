import CoreGraphics
import Foundation
import Testing
@testable import DeskCore

private let mail = TaskbarItemID(bundleID: "mail")
private let notes = TaskbarItemID(bundleID: "notes")
private let finder = TaskbarItemID(bundleID: QuitRule.finder)
private let edge = "com.microsoft.edgemac"

private func window(_ number: UInt32, _ item: TaskbarItemID, minimised: Bool = false) -> TaskbarWindow {
    TaskbarWindow(id: WindowID(number), item: item, title: "w\(number)", isMinimised: minimised)
}

struct TaskbarListTests {
    @Test func openAppsJoinTheEndAndKeepTheirPlaceUntilTheyClose() {
        var list = TaskbarList(pins: [notes])
        list.update(windows: [window(1, mail)], activeWindow: nil)
        list.update(windows: [window(3, finder), window(2, notes), window(1, mail)], activeWindow: WindowID(2))
        #expect(list.items.map(\.id) == [notes, mail, finder])
        #expect(list.items.map(\.isActive) == [true, false, false])
        list.update(windows: [window(3, finder)], activeWindow: nil)
        #expect(list.items.map(\.id) == [notes, finder])
        list.update(windows: [window(4, mail), window(3, finder)], activeWindow: nil)
        #expect(list.items.map(\.id) == [notes, finder, mail])
    }

    @Test func anyButtonMovesAndThePinsFollowTheRow() {
        var list = TaskbarList(pins: [notes, mail])
        list.update(windows: [window(1, finder)], activeWindow: nil)
        list.move(finder, to: 0)
        #expect(list.items.map(\.id) == [finder, notes, mail])
        #expect(list.pins == [notes, mail])
        list.move(notes, to: 2)
        #expect(list.items.map(\.id) == [finder, mail, notes])
        #expect(list.pins == [mail, notes])
    }

    @Test func pinningAndUnpinningAnOpenAppLeaveItInPlace() {
        var list = TaskbarList(pins: [notes])
        list.update(windows: [window(1, mail), window(2, finder)], activeWindow: nil)
        list.pin(mail)
        #expect(list.items.map(\.id) == [notes, mail, finder] && list.pins == [notes, mail])
        list.move(mail, to: 0)
        list.unpin(mail)
        #expect(list.items.map(\.id) == [mail, notes, finder])
    }

    @Test func pinsFromAnotherProcessJoinTheEndUnlessTheAppIsOpen() {
        let music = TaskbarItemID(bundleID: "music")
        var list = TaskbarList(pins: [notes])
        list.update(windows: [window(1, mail), window(2, finder)], activeWindow: nil)
        list.followPins([notes, music, mail])
        #expect(list.items.map(\.id) == [notes, mail, finder, music])
        #expect(list.pins == [notes, mail, music])
        list.followPins([mail, music])
        #expect(list.items.map(\.id) == [mail, finder, music])
    }

    @Test func finderShowsOnlyWithAWindowUnlessPinned() {
        var list = TaskbarList()
        list.update(windows: [window(1, finder)], activeWindow: nil)
        #expect(list.items.map(\.id) == [finder])
        list.update(windows: [], activeWindow: nil)
        #expect(list.items.isEmpty)
        list.pin(finder)
        #expect(list.items.first?.clickAction == .launch)
    }

    @Test func pinningKeepsOneButtonAndUnpinningAnOpenAppKeepsIt() {
        var list = TaskbarList()
        list.update(windows: [window(1, mail)], activeWindow: nil)
        list.pin(mail)
        list.pin(mail)
        #expect(list.items.count == 1 && list.pins == [mail])
        list.unpin(mail)
        #expect(list.items.count == 1 && list.pins.isEmpty)
    }

    @Test func browserProfilesAreSeparateButtonsAndPins() {
        let personal = TaskbarItemID(bundleID: edge, profile: "Personal")
        let work = TaskbarItemID(bundleID: edge, profile: "Work")
        var list = TaskbarList(pins: [work])
        list.update(windows: [window(1, personal), window(2, personal)], activeWindow: nil)
        #expect(list.items.map(\.id) == [work, personal])
        #expect(list.items.map(\.windows.count) == [0, 2])
    }
}

struct TaskbarGapTests {
    private let finder = TaskbarItemID(bundleID: "finder.gap")
    private let mail = TaskbarItemID(bundleID: "mail.gap")
    private let notes = TaskbarItemID(bundleID: "notes.gap")
    private let chat = TaskbarItemID(bundleID: "chat.gap")

    private func pinned() -> TaskbarList { TaskbarList(pins: [finder, mail, notes]) }

    @Test func draggingIntoEmptySpaceLeavesAGapAndDraggingBackClosesIt() {
        var list = pinned()
        list.move(notes, to: 4)
        #expect(list.gaps == [0, 0, 2])
        list.move(notes, to: 2)
        #expect(list.gaps == [0, 0, 0])
    }

    @Test func aButtonDraggedPastOthersLeavesNoHoleAmongThem() {
        var list = pinned()
        list.move(finder, to: 3)
        #expect(list.items.map(\.id) == [mail, notes, finder] && list.gaps == [0, 0, 1])
    }

    @Test func otherButtonsStayWhereTheyAre() {
        var list = pinned()
        list.move(notes, to: 5)
        list.move(mail, to: 3)
        #expect(list.items.map(\.id) == [finder, mail, notes] && list.gaps == [0, 2, 1])
        list.move(finder, to: 9)
        #expect(list.items.map(\.id) == [mail, notes, finder] && list.gaps == [2, 1, 4])
        list.move(finder, to: 0)
        #expect(list.items.map(\.id) == [finder, mail, notes])
    }

    @Test func aClosedAppGivesUpItsPlaceAndKeepsTheGapBeforeTheNext() {
        var list = TaskbarList(pins: [finder])
        let windows = [window(1, mail), window(2, notes)]
        list.update(windows: windows, activeWindow: nil)
        list.move(notes, to: 4)
        list.move(mail, to: 2)
        #expect(list.gaps == [0, 1, 1])
        list.update(windows: [window(2, notes)], activeWindow: nil)
        #expect(list.items.map(\.id) == [finder, notes] && list.gaps == [0, 2])
        list.update(windows: [], activeWindow: nil)
        list.update(windows: [window(3, chat)], activeWindow: nil)
        #expect(list.gaps == [0, 0])
    }

    @Test func pinsRememberTheirGapsAndThoseOfAppsBetweenThem() {
        var list = TaskbarList(pins: [finder])
        list.update(windows: [window(1, chat)], activeWindow: nil)
        list.move(chat, to: 2)
        list.pin(notes)
        list.move(notes, to: 4)
        #expect(list.pinGaps == [TaskbarGap(item: notes, places: 2)])
        #expect(TaskbarList(pins: list.pins, gaps: list.pinGaps).gaps == [0, 2])
    }

    @Test func aGapSavedForAnAppNoLongerPinnedIsForgotten() {
        var list = TaskbarList(pins: [finder], gaps: [TaskbarGap(item: chat, places: 3)])
        list.update(windows: [window(1, chat)], activeWindow: nil)
        #expect(list.gaps == [0, 0])
    }

    @Test func aCrowdedRowGivesUpGapsBeforeButtonsShrink() {
        let roomy = TaskbarRow(size: .medium, count: 3, width: 1800, gaps: [0, 2, 1])
        #expect(roomy.place(of: 2) == 5 && roomy.gaps == [0, 2, 1])
        let width = 4 * (TaskbarSize.medium.buttonSize.width + 2) + 12
        let tight = TaskbarRow(size: .medium, count: 3, width: width, gaps: [0, 2, 1])
        #expect(tight.gaps == [0, 1, 0] && tight.buttonWidth == TaskbarSize.medium.buttonSize.width)
    }
}

struct TaskbarClickTests {
    private func action(_ windows: [TaskbarWindow], active: UInt32? = nil) -> TaskbarItem.ClickAction? {
        var list = TaskbarList(pins: [mail])
        list.update(windows: windows, activeWindow: active.map(WindowID.init))
        return list.items.first?.clickAction
    }

    @Test func followsTheStateOfTheApp() {
        #expect(action([]) == .launch)
        #expect(action([window(1, mail)]) == .activate(WindowID(1)))
        #expect(action([window(1, mail)], active: 1) == .minimise(WindowID(1)))
        #expect(action([window(1, mail, minimised: true)]) == .restore(WindowID(1)))
        #expect(action([window(1, mail), window(2, mail)], active: 1) == .chooseWindow)
    }
}

struct TaskbarRowTests {
    private let row = TaskbarRow(size: .medium, count: 3, width: 1800)

    @Test func aDraggedButtonTakesTheNearestPlace() {
        let second = row.left(of: 1)
        #expect(row.index(nearest: second) == 1)
        #expect(row.index(nearest: second + 25) == 1)
        #expect(row.index(nearest: second + 35) == 2)
    }

    @Test func aDraggedButtonStaysInTheRow() {
        #expect(row.clamped(-300) == row.left(of: 0) && row.index(nearest: -300) == 0)
        // Past the last button lies empty grid, up to the width of the row.
        #expect(row.index(nearest: 3000) > 2)
        #expect(row.clamped(3000) + row.buttonWidth <= 1800)
    }

    @Test func crowdedButtonsShrinkToFit() {
        let largest = TaskbarSize(iconSize: 80)
        let crowded = TaskbarRow(size: largest, count: 30, width: 1800)
        #expect(crowded.left(of: 29) + crowded.buttonWidth <= 1800)
        #expect(crowded.iconSize < crowded.buttonWidth)
        #expect(TaskbarRow(size: largest, count: 5, width: 1800).iconSize == 80)
    }
}

struct TaskbarSizeTests {
    @Test func theBarFollowsTheIcons() {
        #expect([TaskbarSize.small, .medium, .large].map(\.barHeight) == [48, 60, 70])
        for icon in stride(from: TaskbarSize.iconSizes.lowerBound, through: TaskbarSize.iconSizes.upperBound, by: 1) {
            let size = TaskbarSize(iconSize: icon)
            #expect(size.iconSize < size.buttonSize.height && size.buttonSize.height < size.barHeight)
        }
    }

    @Test func staysWithinTheAllowedSizes() {
        #expect(TaskbarSize(iconSize: 5).iconSize == 30 && TaskbarSize(iconSize: 900).iconSize == 80)
        #expect(TaskbarSize(iconSize: 55.4) == TaskbarSize(iconSize: 55))
    }

    @Test func readsNamesFromEarlierVersions() throws {
        #expect(try JSONDecoder().decode(TaskbarSize.self, from: Data("\"large\"".utf8)) == .large)
        let custom = TaskbarSize(iconSize: 63)
        #expect(try JSONDecoder().decode(TaskbarSize.self, from: JSONEncoder().encode(custom)) == custom)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(TaskbarSize.self, from: Data("\"huge\"".utf8)) }
    }
}

struct BrowserTitleTests {
    @Test func findsTheProfileInAnEdgeTitle() {
        let title = BrowserTitle("A - B - Microsoft\u{200B} Edge - Work", bundleID: edge)
        #expect(title == BrowserTitle("A - B - Microsoft Edge - Work", bundleID: edge))
        #expect(title.page == "A - B" && title.profile == "Work")
    }

    @Test func missingProfilesAndOtherAppsHaveNone() {
        #expect(BrowserTitle("Page - Google Chrome", bundleID: "com.google.Chrome").profile == nil)
        #expect(BrowserTitle("", bundleID: edge).profile == nil)
        #expect(BrowserTitle("x - Microsoft Edge - Work", bundleID: "notes").profile == nil)
    }
}

struct TaskbarFitTests {
    private let area = CGRect(x: 0, y: 40, width: 1800, height: 1081)

    @Test func trimsOnlyFullHeightWindows() {
        #expect(TaskbarFit.trimmed(CGRect(x: 0, y: 40, width: 1800, height: 1129), area: area) == area)
        #expect(TaskbarFit.trimmed(area, area: area) == nil)
        #expect(TaskbarFit.trimmed(CGRect(x: 100, y: 700, width: 500, height: 460), area: area) == nil)
        #expect(TaskbarFit.trimmed(CGRect(x: 1900, y: 0, width: 900, height: 1200), area: area) == nil)
    }
}

struct DockSettingsTests {
    private let mine = DockSettings(autohide: false, autohideDelay: nil)

    @Test func aBackupFromACrashIsNeverReplaced() {
        #expect(DockSettings.original(current: mine, backup: nil) == mine)
        #expect(DockSettings.original(current: .hidden, backup: mine) == mine)
        #expect(DockSettings.original(current: .hidden, backup: nil) != .hidden)
    }

    @Test func aBackupWithoutASizeKeepsTheUsersSize() {
        let current = DockSettings(autohide: true, autohideDelay: 100_000, tileSize: 48)
        #expect(DockSettings.original(current: current, backup: mine).tileSize == 48)
        #expect(DockSettings.original(current: .hidden, backup: current).tileSize == 48)
    }

    @Test func survivesSaving() throws {
        let data = try JSONEncoder().encode(mine)
        #expect(try JSONDecoder().decode(DockSettings.self, from: data) == mine)
    }
}

struct DesktopPinTests {
    private let desktops = DesktopList(ids: ["", "b", "c"], current: "b")

    @Test func readsAndWritesWhatMacOSSaves() {
        for pin in [DesktopPin.none, .all, .only(""), .only("c")] {
            #expect(DesktopPin(saved: pin.saved, desktops: desktops) == pin)
        }
        #expect(DesktopPin(saved: "removed", desktops: desktops) == .none)
    }

    @Test func theMenuFollowsWhereTheAppIsPinned() {
        let all = DesktopChoice(title: "Show on All Desktops", pin: .all)
        let pinHere = DesktopChoice(title: "Pin to This Desktop", pin: .only("b"))
        #expect(desktops.choices(for: .none) == [pinHere, all])
        #expect(desktops.choices(for: .only("b")) == [DesktopChoice(title: "Unpin from This Desktop", pin: .none), all])
        #expect(desktops.choices(for: .only("")) == [pinHere, DesktopChoice(title: "Unpin from Desktop 1", pin: .none), all])
        #expect(desktops.choices(for: .all) == [pinHere, DesktopChoice(title: "Show on All Desktops", pin: .none, isChecked: true)])
    }

    @Test func aProfileCanOnlyTurnAllDesktopsOff() {
        let pinHere = DesktopChoice(title: "Pin to This Desktop", pin: .only("b"))
        #expect(desktops.choices(for: .none, isProfile: true) == [pinHere])
        #expect(desktops.choices(for: .all, isProfile: true).last == DesktopChoice(title: "Show on All Desktops", pin: .none, isChecked: true))
    }

    @Test func oneDesktopOffersNothing() {
        #expect(DesktopList(ids: [""], current: "").choices(for: .none).isEmpty)
    }
}
