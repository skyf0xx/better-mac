import Foundation
import CoreGraphics
import Testing
@testable import DeskCore

private let main = Display(
    frame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
    visible: CGRect(x: 0, y: 40, width: 1800, height: 1129), isMain: true
)
private let side = Display(
    frame: CGRect(x: 1800, y: 0, width: 1000, height: 800),
    visible: CGRect(x: 1800, y: 25, width: 1000, height: 775), isMain: false
)
private let layout = ScreenLayout(displays: [main, side], taskbarHeight: 48)
private let area = layout.usableArea(of: main)
private let id = WindowID(7)
private let normal = CGRect(x: 200, y: 150, width: 800, height: 600)

struct ScreenLayoutTests {
    @Test func onlyTheMainDisplayReservesTheTaskbar() {
        #expect(area == CGRect(x: 0, y: 40, width: 1800, height: 1081))
        #expect(layout.usableArea(of: side) == side.visible)
    }

    @Test func picksTheDisplayShowingMostOfTheWindow() {
        #expect(layout.display(for: CGRect(x: 1700, y: 100, width: 600, height: 300)) == side)
        #expect(layout.display(for: CGRect(x: -900, y: 100, width: 300, height: 300)) == main)
    }
}

struct SnapZoneTests {
    @Test func recognisesAWindowThatFillsAZone() {
        for zone in SnapZone.allCases {
            #expect(SnapZone.filled(by: zone.frame(in: area).insetBy(dx: 2, dy: 2), in: area) == zone)
        }
        #expect(SnapZone.filled(by: normal, in: area) == nil)
    }

    @Test(arguments: [
        (CGPoint(x: 0, y: 600), SnapZone.left), (CGPoint(x: 0, y: 20), .topLeft),
        (CGPoint(x: 2, y: 1168), .bottomLeft), (CGPoint(x: 2799, y: 400), .right),
        (CGPoint(x: 2799, y: 10), .topRight), (CGPoint(x: 2799, y: 799), .bottomRight),
        (CGPoint(x: 900, y: 0), .top), (CGPoint(x: 2300, y: 3), .top),
    ])
    func sidesAndCorners(point: CGPoint, zone: SnapZone) {
        #expect(SnapZone.at(point, in: layout) == zone)
    }

    @Test func awayFromTheSidesNothingSnaps() {
        #expect(SnapZone.at(CGPoint(x: 900, y: 600), in: layout) == nil)
        #expect(SnapZone.at(CGPoint(x: 900, y: 1168), in: layout) == nil)
    }

    @Test func zonesTileAnOddSizedAreaExactly() {
        let odd = CGRect(x: 3, y: 5, width: 1001, height: 701)
        let quarters: [SnapZone] = [.topLeft, .topRight, .bottomLeft, .bottomRight]
        let covered = quarters.map { $0.frame(in: odd) }
        #expect(covered.reduce(0) { $0 + $1.width * $1.height } == odd.width * odd.height)
        #expect(covered.reduce(CGRect.null) { $0.union($1) } == odd)
        #expect(SnapZone.top.frame(in: odd) == odd)
        #expect(SnapZone.left.frame(in: odd).union(SnapZone.right.frame(in: odd)) == odd)
    }
}

struct WindowPlacementsTests {
    @Test func maximiseThenRestoreReturnsToTheSavedFrame() {
        var placements = WindowPlacements()
        #expect(placements.toggleTarget(id, frame: normal, area: area) == area)
        placements.place(id, from: normal, accepted: area, maximised: true)
        #expect(placements.toggleTarget(id, frame: area, area: area) == normal)
    }

    @Test func aSmallWindowInTheCornerIsNotMaximised() {
        let corner = CGRect(origin: area.origin, size: CGSize(width: 500, height: 400))
        #expect(!WindowPlacements().isMaximised(id, frame: corner, area: area))
    }

    @Test func aLeftSnappedWindowMaximisesAndStillRestoresToItsOriginalFrame() {
        var placements = WindowPlacements()
        let left = SnapZone.left.frame(in: area)
        placements.place(id, from: normal, accepted: left, maximised: false)
        #expect(placements.toggleTarget(id, frame: left, area: area) == area)
        placements.place(id, from: left, accepted: area, maximised: true)
        #expect(placements.toggleTarget(id, frame: area, area: area) == normal)
    }

    @Test func aWindowThatOnlyPartlyGrewStillRestores() {
        var placements = WindowPlacements()
        let capped = CGRect(origin: area.origin, size: CGSize(width: 900, height: 700))
        placements.place(id, from: normal, accepted: capped, maximised: true)
        #expect(placements.toggleTarget(id, frame: capped, area: area) == normal)
    }

    @Test func movingAPlacedWindowEndsItsPlacement() {
        var placements = WindowPlacements()
        let left = SnapZone.left.frame(in: area)
        placements.place(id, from: normal, accepted: left, maximised: false)
        #expect(placements.savedFrame(id, frame: left.offsetBy(dx: 80, dy: 60)) == nil)
    }

    @Test func aWindowMaximisedElsewhereRestoresInsideTheArea() {
        let target = WindowPlacements().toggleTarget(id, frame: area, area: area)
        #expect(target != area && area.contains(target))
    }

    @Test func closedWindowsAreForgotten() {
        var placements = WindowPlacements()
        placements.place(id, from: normal, accepted: area, maximised: true)
        placements.keepOnly([])
        #expect(placements.savedFrame(id, frame: area) == nil)
    }

    @Test func draggingOffKeepsThePointerOnTheTitleBar() {
        let pointer = CGPoint(x: 1700, y: 50)
        let detached = WindowPlacements.detachedFrame(saved: normal, placed: area, pointer: pointer)
        #expect(detached.size == normal.size)
        #expect(detached.minX < pointer.x && pointer.x < detached.maxX)
    }
}

struct QuitRuleTests {
    @Test func quitsOnlyWithTheLastWindow() {
        #expect(QuitRule().shouldQuit("a.b", remainingWindows: 0))
        #expect(!QuitRule().shouldQuit("a.b", remainingWindows: 1))
    }

    @Test func finderAndExceptionsKeepRunning() {
        var rule = QuitRule()
        rule.setKeepsRunning(true, for: "chat.app")
        rule.setKeepsRunning(false, for: QuitRule.finder)
        #expect(!rule.shouldQuit("chat.app", remainingWindows: 0))
        #expect(!rule.shouldQuit(QuitRule.finder, remainingWindows: 0))
        rule.setKeepsRunning(false, for: "chat.app")
        #expect(rule.shouldQuit("chat.app", remainingWindows: 0))
    }
}

struct WindowDragTests {
    @Test func snapsOnlyWhileTheWindowMoves() {
        var drag = WindowDrag(window: id, startFrame: normal)
        drag.update(pointer: CGPoint(x: 0, y: 600), frame: normal, layout: layout)
        #expect(drag.zone == nil)
        drag.update(pointer: CGPoint(x: 0, y: 600), frame: normal.offsetBy(dx: -200, dy: 0), layout: layout)
        #expect(drag.zone == .left)
        drag.update(pointer: CGPoint(x: 700, y: 600), frame: normal, layout: layout)
        #expect(drag.zone == nil)
    }

    @Test func resizingFromTheLeftEdgeIsNotADrag() {
        var drag = WindowDrag(window: id, startFrame: normal)
        let resized = CGRect(x: 0, y: 150, width: 1000, height: 600)
        drag.update(pointer: CGPoint(x: 0, y: 600), frame: resized, layout: layout)
        #expect(!drag.isMoving && drag.zone == nil)
    }
}

struct SavedPlacementsTests {
    @Test func aSavedMaximiseStillRestoresTheEarlierSize() throws {
        let area = CGRect(x: 0, y: 25, width: 1000, height: 700), own = CGRect(x: 100, y: 100, width: 400, height: 300)
        var placements = WindowPlacements()
        placements.place(WindowID(1), from: own, accepted: area, maximised: true)
        let saved = try JSONEncoder().encode(placements)
        let loaded = try JSONDecoder().decode(WindowPlacements.self, from: saved)
        #expect(loaded == placements)
        #expect(loaded.toggleTarget(WindowID(1), frame: area, area: area) == own)
    }
}
