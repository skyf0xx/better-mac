import AppKit

/// An open or save dialog of any app.
@MainActor
public struct FileDialog {
    private static let dialogs: Set<String> = ["open-panel", "save-panel"]
    private static let pathBox = "GoToWindow"
    private static let pathField = "PathTextField"
    private static let gKey: CGKeyCode = 5
    private static let pathBoxWait = Duration.seconds(2)
    private static let poll = Duration.milliseconds(20)

    private let app: AccessibilityElement
    private let showsPathBox: Bool

    /// The dialog that has the keyboard, if any.
    public static func inFront() -> FileDialog? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AccessibilityElement.app(pid)
        guard let window = app.element(kAXFocusedWindowAttribute), let name: String = window.value(kAXIdentifierAttribute) else { return nil }
        guard dialogs.contains(name) || name == pathBox else { return nil }
        return FileDialog(app: app, showsPathBox: name == pathBox)
    }

    /// Opens the path box and fills it in. The user presses Return.
    /// - Returns: false when the path box did not open.
    public func openPathBox(filledWith path: String, post: (CGEvent) -> Void) async -> Bool {
        if !showsPathBox { Self.pathBoxKeys().forEach(post) }
        let clock = ContinuousClock(), end = clock.now + Self.pathBoxWait
        while clock.now < end {
            if let field = app.element(kAXFocusedUIElementAttribute), field.value(kAXIdentifierAttribute) == Self.pathField {
                return field.set(kAXValueAttribute, to: path as CFString)
            }
            try? await Task.sleep(for: Self.poll)
        }
        return false
    }

    /// Shift-Command-G.
    static func pathBoxKeys() -> [CGEvent] {
        [true, false].compactMap { isDown in
            let event = CGEvent(keyboardEventSource: nil, virtualKey: gKey, keyDown: isDown)
            event?.flags = [.maskCommand, .maskShift]
            return event
        }
    }
}
