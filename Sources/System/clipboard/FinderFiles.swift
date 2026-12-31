import AppKit
import ApplicationServices

/// Finder's file area: whether it has the keyboard, and the shortcuts it answers to.
@MainActor
public enum FinderFiles {
    private static let bundleID = "com.apple.finder"
    private static let textRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]

    /// True when keys go to files in a Finder window or on the desktop, rather than to text or another app.
    public static var hasKeyboard: Bool {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID else { return false }
        // Spotlight and similar panels take the keyboard without becoming the front app.
        let system = AccessibilityElement(AXUIElementCreateSystemWide())
        guard let app = system.element(kAXFocusedApplicationAttribute), isFinder(app) else { return false }
        guard let focus = system.element(kAXFocusedUIElementAttribute) else {
            // Finder reports no focus on an untouched desktop, and also in its prompts, which are windows.
            return app.elements(kAXWindowsAttribute).isEmpty
        }
        guard isFinder(focus), let role = focus.role else { return false }
        return !textRoles.contains(role)
    }

    private static func isFinder(_ element: AccessibilityElement) -> Bool {
        element.pid.flatMap(NSRunningApplication.init(processIdentifier:))?.bundleIdentifier == bundleID
    }

    /// Command-C: Copy.
    public static func copyKeys() -> [CGEvent] { keys(8, .maskCommand) }

    /// Option-Command-V: Move Item Here.
    public static func moveKeys() -> [CGEvent] { keys(9, [.maskCommand, .maskAlternate]) }

    private static func keys(_ key: CGKeyCode, _ flags: CGEventFlags) -> [CGEvent] {
        [true, false].compactMap { down in
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
            event?.flags = flags
            return event
        }
    }
}
