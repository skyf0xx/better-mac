import AppKit
import ApplicationServices

/// Checks that an event tap can take Command-Tab before the Dock's app switcher sees it.
@main
struct Probe {
    struct Failure: Error {}
    static let tab: CGKeyCode = 48, escape: CGKeyCode = 53, command: CGKeyCode = 55
    @MainActor static var seen: [CGEventType] = []

    @MainActor static func main() throws {
        setvbuf(stdout, nil, _IONBF, 0)
        _ = NSApplication.shared
        try check(AXIsProcessTrusted(), "Accessibility is granted to the program running this probe")
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier

        let tap = try makeTap()
        CGEvent.tapEnable(tap: tap, enable: false)
        let control = commandTab()
        try check(control, "without the tap, Command-Tab opens the system switcher")

        CGEvent.tapEnable(tap: tap, enable: true)
        seen = []
        let intercepted = commandTab()
        CFMachPortInvalidate(tap)
        try check(!intercepted, "with the tap, the system switcher stays closed")
        try check(seen.contains(.keyDown), "the tap receives Command-Tab")
        try check(seen.filter { $0 == .flagsChanged }.count >= 2, "the tap receives Command going down and up")

        try check(commandTab(), "the system switcher works again once the tap is gone")
        wait(0.3)
        try check(NSWorkspace.shared.frontmostApplication?.processIdentifier == front, "Escape left the front app alone")
        print("probe passed")
    }

    /// Presses Command-Tab, reports whether the system switcher opened, and cancels it.
    @MainActor static func commandTab() -> Bool {
        press(command, true, .maskCommand)
        press(tab, true, .maskCommand)
        press(tab, false, .maskCommand)
        wait(0.6)
        let opened = isSystemSwitcherOpen()
        press(escape, true, .maskCommand)
        press(escape, false, .maskCommand)
        wait(0.1)
        press(command, false, [])
        wait(0.4)
        return opened
    }

    @MainActor static func isSystemSwitcherOpen() -> Bool {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return false }
        let children = value(AXUIElementCreateApplication(dock.processIdentifier), "AXChildren") as? [AXUIElement] ?? []
        return children.contains { value($0, "AXSubrole") as? String == "AXProcessSwitcherList" }
    }

    @MainActor static func makeTap() throws -> CFMachPort {
        let mask = [CGEventType.keyDown, .flagsChanged].reduce(CGEventMask(0)) { $0 | 1 << CGEventMask($1.rawValue) }
        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, _ in
                let key = event.getIntegerValueField(.keyboardEventKeycode)
                MainActor.assumeIsolated { Probe.seen.append(type) }
                return type == .keyDown && key == Int64(Probe.tab) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: nil
        )
        try check(tap != nil, "an event tap is allowed")
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return tap!
    }

    @MainActor static func press(_ key: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
        wait(0.03)
    }

    static func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
    }

    static func check(_ condition: Bool, _ message: String) throws {
        print(condition ? "ok: \(message)" : "FAILED: \(message)")
        if !condition { throw Failure() }
    }
}
