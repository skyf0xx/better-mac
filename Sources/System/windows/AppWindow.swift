import AppKit
import DeskCore

/// A window of another app that can be moved and resized.
@MainActor
public struct AppWindow {
    public let id: WindowID
    public let pid: pid_t
    public let element: AccessibilityElement

    /// Nil when the element is not a window known to the window server.
    public init?(_ element: AccessibilityElement) {
        guard element.role == kAXWindowRole, let id = WindowServer.id(of: element), let pid = element.pid else { return nil }
        self.id = id
        self.pid = pid
        self.element = element
    }

    /// The window that holds a control.
    public init?(containing element: AccessibilityElement) {
        if element.role == kAXWindowRole {
            self.init(element)
        } else if let window = element.element(kAXWindowAttribute) {
            self.init(window)
        } else {
            return nil
        }
    }

    public static func focused() -> AppWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let window = AccessibilityElement.app(app.processIdentifier).element(kAXFocusedWindowAttribute) else { return nil }
        return AppWindow(window)
    }

    public var app: NSRunningApplication? { NSRunningApplication(processIdentifier: pid) }
    public var frame: CGRect? { element.frame }
    public var isFullScreen: Bool { element.value("AXFullScreen") ?? false }
    public var isResizable: Bool { element.isSettable(kAXSizeAttribute) }
    /// True while a save prompt or similar is attached to the window.
    public var hasSheet: Bool { element.children.contains { $0.role == kAXSheetRole } }

    /// Requests a frame and returns the one the app accepted, moved back inside `area` if the app kept a larger size.
    @discardableResult
    public func move(to target: CGRect, inside area: CGRect) -> CGRect? {
        // Size goes first and last: macOS limits a resize to what fits at the window's current position.
        element.set(size: target.size)
        element.set(position: target.origin)
        element.set(size: target.size)
        guard let accepted = frame else { return nil }
        let origin = CGPoint(
            x: max(area.minX, min(accepted.minX, area.maxX - accepted.width)),
            y: max(area.minY, min(accepted.minY, area.maxY - accepted.height))
        )
        guard origin != accepted.origin else { return accepted }
        element.set(position: origin)
        return frame
    }

    public func setSize(_ size: CGSize) {
        element.set(size: size)
    }
}
