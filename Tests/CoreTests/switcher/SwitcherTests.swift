import CoreGraphics
import Testing
@testable import DeskCore

private func ids(_ numbers: UInt32...) -> [WindowID] { numbers.map { WindowID($0) } }

struct RecentWindowsTests {
    @Test func theLastUsedWindowComesFirst() {
        var recent = RecentWindows(frontToBack: ids(1, 2, 3))
        recent.used(WindowID(3))
        let sorted = recent.sorted(ids(1, 2, 3))
        #expect(sorted == ids(3, 1, 2))
    }

    @Test func unusedWindowsGoLastAndClosedOnesAreForgotten() {
        var recent = RecentWindows(frontToBack: ids(1, 2))
        let sorted = recent.sorted(ids(9, 2, 8))
        #expect(sorted == ids(2, 9, 8))
        let reopened = recent.sorted(ids(1, 2))
        #expect(reopened == ids(2, 1))
    }
}

struct SwitcherSelectionTests {
    private func selection(_ windows: [WindowID], active: UInt32? = nil, backwards: Bool = false) -> SwitcherSelection? {
        SwitcherSelection(windows: windows, active: active.map { WindowID($0) }, backwards: backwards)
    }

    @Test func startsOnThePreviousWindow() {
        #expect(selection(ids(1, 2, 3), active: 1)?.selected == WindowID(2))
        #expect(selection(ids(1, 2, 3), active: 1, backwards: true)?.selected == WindowID(3))
    }

    @Test func startsOnTheFirstWindowWhenNoneIsActive() {
        #expect(selection(ids(1, 2))?.selected == WindowID(1))
        #expect(selection(ids(1), active: 1)?.selected == WindowID(1))
        #expect(selection([]) == nil)
    }

    @Test func nextAndPreviousWrap() throws {
        var chosen = try #require(selection(ids(1, 2, 3), active: 1, backwards: true))
        chosen.move(.next, columns: 2)
        #expect(chosen.selected == WindowID(1))
        chosen.move(.previous, columns: 2)
        #expect(chosen.selected == WindowID(3))
    }

    @Test func upAndDownStayInsideTheRows() throws {
        var chosen = try #require(selection(ids(1, 2, 3, 4, 5), active: 1))
        chosen.move(.up, columns: 3)
        #expect(chosen.selected == WindowID(2))
        chosen.move(.next, columns: 3)
        chosen.move(.down, columns: 3)
        #expect(chosen.selected == WindowID(5))
        chosen.move(.down, columns: 3)
        #expect(chosen.selected == WindowID(5))
        chosen.move(.up, columns: 3)
        #expect(chosen.selected == WindowID(2))
    }

    @Test func aClosedWindowLeavesTheSelectionInPlace() throws {
        var chosen = try #require(selection(ids(1, 2, 3), active: 1, backwards: true))
        let two = chosen.keepOnly([WindowID(2), WindowID(3)])
        #expect(two)
        #expect(chosen.selected == WindowID(3))
        let one = chosen.keepOnly([WindowID(2)])
        #expect(one)
        #expect(chosen.selected == WindowID(2))
        let none = chosen.keepOnly([])
        #expect(!none)
    }
}

struct SwitcherKeyTests {
    @Test func opensWithCommandTabOnly() {
        #expect(SwitcherKey.opens(48, flags: .maskCommand))
        #expect(SwitcherKey.opens(48, flags: [.maskCommand, .maskShift]))
        #expect(!SwitcherKey.opens(48, flags: [.maskCommand, .maskControl]))
        #expect(!SwitcherKey.opens(48, flags: []))
        #expect(!SwitcherKey.opens(7, flags: .maskCommand))
    }

    @Test func shiftTabGoesBack() {
        #expect(SwitcherKey(48, flags: .maskCommand) == .move(.next))
        #expect(SwitcherKey(48, flags: [.maskCommand, .maskShift]) == .move(.previous))
        #expect(SwitcherKey(53, flags: .maskCommand) == .cancel)
        #expect(SwitcherKey(12, flags: .maskCommand) == .other)
    }
}

struct SwitcherExclusionsTests {
    @Test func appsCanBeLeftOutAndPutBack() {
        var exclusions = SwitcherExclusions()
        exclusions.setExcluded(true, "a.app")
        #expect(exclusions.contains("a.app"))
        exclusions.setExcluded(false, "a.app")
        #expect(!exclusions.contains("a.app"))
    }
}
