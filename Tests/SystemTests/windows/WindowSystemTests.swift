import AppKit
import ApplicationServices
import DeskCore
import Testing
@testable import DeskSystem

@MainActor
struct DisplaysTests {
    @Test func flippingTwiceReturnsTheSameRect() {
        let rect = CGRect(x: 10, y: 20, width: 300, height: 400)
        #expect(Displays.flipped(rect, mainHeight: 1169).minY == 749)
        #expect(Displays.flipped(Displays.flipped(rect, mainHeight: 1169), mainHeight: 1169) == rect)
    }
}

@MainActor
struct RunningAppTests {
    @Test func aProcessIsFoundByItsProgram() throws {
        let sleeper = Process()
        sleeper.arguments = ["30"]
        let program = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: "sleep-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: URL(filePath: "/bin/sleep"), to: program)
        defer { try? FileManager.default.removeItem(at: program) }
        sleeper.executableURL = program
        try sleeper.run()
        let path = try #require(ProcessList.path(of: sleeper.processIdentifier))
        #expect(ProcessList.pid(running: path) == sleeper.processIdentifier)
        sleeper.terminate()
        sleeper.waitUntilExit()
        #expect(ProcessList.pid(running: path) == nil)
        #expect(!ProcessList.isRunning(sleeper.processIdentifier))
    }

    @Test func everyRegularAppHasAProcess() {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            #expect(app.pid != nil, "\(app.bundleIdentifier ?? "")")
        }
    }
}

/// Needs Accessibility for the program that runs the tests.
@MainActor
@Suite(.serialized, .enabled(if: AXIsProcessTrusted()))
struct LiveWindowTests {
    @Test func controlsWindowsOfAnotherApp() throws {
        let fixture = try WindowFixture()
        defer { fixture.stop() }
        let window = fixture.window
        let start = try #require(window.frame)
        let layout = Displays.layout()
        let area = layout.usableArea(of: try #require(layout.display(for: start)))

        #expect(window.isResizable && !window.isFullScreen && !window.hasSheet)
        #expect(window.move(to: area, inside: area) == area)
        #expect(window.move(to: start, inside: area) == start)

        let cornered = try #require(window.move(
            to: CGRect(x: area.maxX - 100, y: area.maxY - 80, width: 100, height: 80), inside: area
        ))
        #expect(cornered.width == 400 && area.contains(cornered))
        window.move(to: start, inside: area)

        #expect(WindowServer.windows(of: fixture.pid) == [window.id], "a window that was never shown is not counted")

        // The window server needs a moment to catch up with the last move.
        usleep(300_000)
        let close = try #require(window.element.element(kAXCloseButtonAttribute)?.frame)
        let green = try #require(window.element.element(kAXFullScreenButtonAttribute)?.frame)
        if case .closeButton(let hit) = PointerTarget.at(CGPoint(x: close.midX, y: close.midY)) {
            #expect(hit.id == window.id)
        } else {
            Issue.record("close button not recognised")
        }
        if case .greenButton = PointerTarget.at(CGPoint(x: green.midX, y: green.midY)) {} else {
            Issue.record("green button not recognised")
        }
        if case .titleBar = PointerTarget.at(CGPoint(x: start.midX, y: start.minY + 14)) {} else {
            Issue.record("title bar not recognised")
        }
        if case .other = PointerTarget.at(CGPoint(x: start.midX, y: start.midY + 40)) {} else {
            Issue.record("window content mistaken for a title bar")
        }

        window.element.set(kAXMinimizedAttribute, to: kCFBooleanTrue)
        usleep(900_000)
        #expect(WindowServer.windows(of: fixture.pid) == [window.id], "a minimised window is still counted")

        window.element.set(kAXMinimizedAttribute, to: kCFBooleanFalse)
        usleep(900_000)
        let button = try #require(window.element.element(kAXCloseButtonAttribute))
        AXUIElementPerformAction(button.raw, kAXPressAction as CFString)
        usleep(500_000)
        #expect(WindowServer.windows(of: fixture.pid).isEmpty, "a closed window kept in memory is not counted")
    }
}

@MainActor
struct ShowingSpacesTests {
    @Test func takesTheSpaceEachDisplayShows() {
        let displays: [[String: Any]] = [
            ["Current Space": ["id64": NSNumber(value: 5)], "Spaces": [["id64": NSNumber(value: 4)]]],
            ["Current Space": ["id64": NSNumber(value: 9)]],
        ]
        #expect(WindowServer.showingSpaces(displays) == [5, 9])
    }
}
