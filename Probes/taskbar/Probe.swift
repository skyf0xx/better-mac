import AppKit
import ApplicationServices
import ScreenCaptureKit

@_silgen_name("CGSMainConnectionID") func CGSMainConnectionID() -> Int32
@_silgen_name("CGSCopySpacesForWindows")
func CGSCopySpacesForWindows(_ connection: Int32, _ mask: Int32, _ windows: CFArray) -> Unmanaged<CFArray>?
@_silgen_name("CGSCopyManagedDisplaySpaces")
func CGSCopyManagedDisplaySpaces(_ connection: Int32) -> Unmanaged<CFArray>?
@_silgen_name("CGSProcessAssignToSpace")
func CGSProcessAssignToSpace(_ connection: Int32, _ process: pid_t, _ space: UInt64) -> Int32
@_silgen_name("CGSProcessAssignToAllSpaces")
func CGSProcessAssignToAllSpaces(_ connection: Int32, _ process: pid_t) -> Int32
@_silgen_name("CGSMoveWindowsToManagedSpace")
func CGSMoveWindowsToManagedSpace(_ connection: Int32, _ windows: CFArray, _ space: UInt64)

@main
struct Probe {
    struct Failure: Error {}

    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--fixture") { runFixture() }
        // ScreenCaptureKit aborts in a program that has not connected to the window server.
        _ = NSApplication.shared
        try check(CGPreflightScreenCaptureAccess(), "Screen Recording is granted to the program running this probe")

        let fixture = Process()
        fixture.executableURL = URL(filePath: CommandLine.arguments[0])
        fixture.arguments = ["--fixture"]
        try fixture.run()
        defer { fixture.terminate() }
        try await Task.sleep(for: .seconds(1.5))

        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
        guard let window = content.windows.first(where: { $0.owningApplication?.processID == fixture.processIdentifier && $0.frame.height > 200 })
        else { try check(false, "ScreenCaptureKit lists the test window"); return }
        let settings = SCStreamConfiguration()
        settings.width = 320
        settings.height = 200
        let clock = ContinuousClock()
        let began = clock.now
        let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: settings)
        try check(image.width == 320, "a window preview is captured in \(clock.now - began)")

        let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID())?.takeRetainedValue() as? [[String: Any]] ?? []
        let spaces = displays.reduce(0) { $0 + (($1["Spaces"] as? [Any])?.count ?? 0) }
        try check(spaces > 0, "the window server lists Spaces: \(spaces)")
        try await checkAssigning(fixture.processIdentifier, window: window.windowID, displays: displays)
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let elsewhere = list.filter { info in
            guard info[kCGWindowLayer as String] as? Int == 0, let number = info[kCGWindowNumber as String] as? CGWindowID else { return false }
            return assigned(number, 7) && !assigned(number, 5)
        }
        print("note: normal windows on other Spaces right now: \(elsewhere.count)")

        for (bundleID, name) in [("com.microsoft.edgemac", "Microsoft Edge"), ("com.google.Chrome", "Google Chrome")] {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else {
                print("note: \(name) is not running, profiles not checked")
                continue
            }
            let element = AXUIElementCreateApplication(app.processIdentifier)
            let titles = (value(element, "AXWindows") as? [AXUIElement] ?? []).compactMap { value($0, "AXTitle") as? String }
            let named = titles.filter { title in
                // Edge puts a zero-width space inside its own name.
                title.replacing("\u{200B}", with: "").range(of: " - \(name) - ") != nil
            }
            print("note: \(name) windows naming a profile: \(named.count) of \(titles.count)")
            if !titles.isEmpty { try check(!named.isEmpty, "\(name) names the profile in its Accessibility title") }
            let menus = value(element, "AXMenuBar").map { children($0 as! AXUIElement) } ?? []
            try check(menus.contains { value($0, "AXTitle") as? String == "Profiles" }, "\(name) has a Profiles menu")
        }
        print("probe passed")
    }

    @MainActor static func checkAssigning(_ process: pid_t, window: CGWindowID, displays: [[String: Any]]) async throws {
        let main = displays.first { $0["Display Identifier"] as? String == "Main" } ?? displays.first
        let desktops = (main?["Spaces"] as? [[String: Any]] ?? []).filter { $0["type"] as? Int == 0 }.compactMap { $0["id64"] as? UInt64 }
        let current = (main?["Current Space"] as? [String: Any])?["id64"] as? UInt64
        guard let other = desktops.first(where: { $0 != current }) else {
            print("note: only one desktop, assigning apps not checked")
            return
        }
        _ = CGSProcessAssignToSpace(CGSMainConnectionID(), process, other)
        try await Task.sleep(for: .milliseconds(500))
        try check(spaces(of: window) == [other], "another app's window moves to an assigned desktop")
        _ = CGSProcessAssignToAllSpaces(CGSMainConnectionID(), process)
        try await Task.sleep(for: .milliseconds(500))
        try check(spaces(of: window).isSuperset(of: desktops), "another app's window shows on all desktops")

        let own = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 1, height: 1), styleMask: [.titled], backing: .buffered, defer: false)
        own.isReleasedWhenClosed = false
        own.alphaValue = 0
        own.orderFrontRegardless()
        defer { own.close() }
        CGSMoveWindowsToManagedSpace(CGSMainConnectionID(), [own.windowNumber] as CFArray, other)
        try await Task.sleep(for: .milliseconds(500))
        try check(spaces(of: CGWindowID(own.windowNumber)) == [other], "a window of this program moves to another desktop")
    }

    static func spaces(of window: CGWindowID) -> Set<UInt64> {
        Set(CGSCopySpacesForWindows(CGSMainConnectionID(), 7, [window] as CFArray)?.takeRetainedValue() as? [UInt64] ?? [])
    }

    @MainActor static func runFixture() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let window = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 420, height: 260), styleMask: [.titled], backing: .buffered, defer: false)
        window.orderFrontRegardless()
        let parent = getppid()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in if getppid() != parent { exit(0) } }
        app.run()
        exit(0)
    }

    static func assigned(_ number: CGWindowID, _ mask: Int32) -> Bool {
        let found = CGSCopySpacesForWindows(CGSMainConnectionID(), mask, [number] as CFArray)?.takeRetainedValue()
        return found.map { CFArrayGetCount($0) > 0 } ?? false
    }

    static func value(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success ? result : nil
    }

    static func children(_ element: AXUIElement) -> [AXUIElement] { value(element, "AXChildren") as? [AXUIElement] ?? [] }

    static func check(_ condition: Bool, _ claim: String) throws {
        print(condition ? "ok:" : "FAILED:", claim)
        if !condition { throw Failure() }
    }
}
