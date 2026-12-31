import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
func AXWindowNumber(_ element: AXUIElement, _ number: UnsafeMutablePointer<CGWindowID>) -> AXError

@main
struct Probe {
    @MainActor static func main() throws {
        if CommandLine.arguments.contains("--fixture") { runFixture() }

        try check(AXIsProcessTrusted(), "Accessibility is granted to the program running this probe")

        let fixture = Process()
        fixture.executableURL = URL(filePath: CommandLine.arguments[0])
        fixture.arguments = ["--fixture"]
        try fixture.run()
        defer { fixture.terminate() }

        let app = AXUIElementCreateApplication(fixture.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1)
        var windows: [AXUIElement] = []
        for _ in 0..<50 where windows.isEmpty {
            usleep(100_000)
            windows = value(app, kAXWindowsAttribute) ?? []
        }
        let window = try require(windows.first, "test window is listed")

        let system = AXUIElementCreateSystemWide()
        for (attribute, subroles) in [
            (kAXCloseButtonAttribute, [kAXCloseButtonSubrole]),
            (kAXMinimizeButtonAttribute, [kAXMinimizeButtonSubrole]),
            (kAXFullScreenButtonAttribute, [kAXFullScreenButtonSubrole, kAXZoomButtonSubrole]),
        ] {
            let button: AXUIElement = try require(value(window, attribute), "\(attribute) exists")
            let hit = try element(system, at: center(of: button))
            let subrole: String = value(hit, kAXSubroleAttribute) ?? "none"
            try check(subroles.contains(subrole), "pointer over \(attribute) reports \(subrole)")
        }

        let start = frame(of: window)
        let title = try element(system, at: CGPoint(x: start.midX, y: start.minY + 14))
        let titleRole: String = value(title, kAXRoleAttribute) ?? "none"
        try check([kAXWindowRole, kAXStaticTextRole, kAXToolbarRole].contains(titleRole), "pointer over title bar reports \(titleRole)")

        let screen = try require(NSScreen.screens.first, "main display exists")
        let visible = screen.visibleFrame
        let target = CGRect(x: visible.minX, y: screen.frame.maxY - visible.maxY, width: visible.width, height: visible.height - 48)
        let clock = ContinuousClock()
        let elapsed = clock.measure { set(window, target) }
        let maximised = frame(of: window)
        try check(maximised == target, "window fills the usable area above a 48-point bar: \(maximised) in \(elapsed)")
        set(window, start)
        try check(frame(of: window) == start, "window returns to its saved frame")

        set(window, CGRect(x: start.minX, y: start.minY, width: 100, height: 80))
        let refused = frame(of: window)
        try check(refused.width == 400 && refused.origin == start.origin, "a window that refuses a size keeps its minimum: \(refused.size)")

        var number: CGWindowID = 0
        try check(AXWindowNumber(window, &number) == .success && number != 0, "window number is available")
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        usleep(900_000)
        let remaining: [AXUIElement] = value(app, kAXWindowsAttribute) ?? []
        try check(remaining.count == 1, "a minimised window is still listed")
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        try check(list.contains { ($0[kCGWindowNumber as String] as? CGWindowID) == number }, "window server lists the same window number")

        var roles: [String: Int] = [:]
        for x in stride(from: CGFloat(10), to: screen.frame.width, by: 20) {
            if let hit = try? element(system, at: CGPoint(x: x, y: 12)) {
                roles[value(hit, kAXRoleAttribute) ?? "none", default: 0] += 1
            }
        }
        print("note: roles across the menu bar: \(roles)")
        print("probe passed")
    }

    @MainActor static func runFixture() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let window = NSWindow(
            contentRect: NSRect(x: 300, y: 300, width: 420, height: 240),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
        )
        window.title = "Window probe"
        window.minSize = NSSize(width: 400, height: 200)
        window.level = .floating
        window.collectionBehavior = .fullScreenPrimary
        window.orderFrontRegardless()
        app.run()
        exit(0)
    }

    static func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
        return result as? T
    }

    static func element(_ system: AXUIElement, at point: CGPoint) throws -> AXUIElement {
        var hit: AXUIElement?
        AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit)
        return try require(hit, "an element exists at \(point)", quiet: true)
    }

    static func frame(of element: AXUIElement) -> CGRect {
        var origin = CGPoint.zero, size = CGSize.zero
        if let raw: AXValue = value(element, kAXPositionAttribute) { AXValueGetValue(raw, .cgPoint, &origin) }
        if let raw: AXValue = value(element, kAXSizeAttribute) { AXValueGetValue(raw, .cgSize, &size) }
        return CGRect(origin: origin, size: size)
    }

    static func center(of element: AXUIElement) -> CGPoint {
        let frame = frame(of: element)
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    static func set(_ window: AXUIElement, _ frame: CGRect) {
        var origin = frame.origin, size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
    }

    struct Failure: Error { let claim: String }

    static func check(_ condition: Bool, _ claim: String) throws {
        print(condition ? "ok:" : "FAILED:", claim)
        if !condition { throw Failure(claim: claim) }
    }

    static func require<T>(_ value: T?, _ claim: String, quiet: Bool = false) throws -> T {
        guard let value else { print("FAILED:", claim); throw Failure(claim: claim) }
        if !quiet { print("ok:", claim) }
        return value
    }
}
