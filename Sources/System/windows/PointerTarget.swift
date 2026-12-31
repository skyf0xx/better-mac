import AppKit

/// What a click would land on, as far as window behaviour is concerned.
@MainActor
public enum PointerTarget {
    case closeButton(AppWindow)
    case greenButton(AppWindow)
    case titleBar(AppWindow)
    case emptyMenuBar
    case other

    /// Covers the tallest standard title bar with a toolbar.
    private static let titleReach: CGFloat = 56
    /// Plain containers this near the top belong to a custom title bar, as in browsers.
    private static let customTitleReach: CGFloat = 40

    /// Checks window positions before asking the app, so clicks inside a window cost it nothing.
    public static func at(_ point: CGPoint) -> PointerTarget {
        if isInMenuBar(point) {
            return AccessibilityElement.at(point)?.role == kAXMenuBarRole ? .emptyMenuBar : .other
        }
        guard WindowServer.isNearWindowTop(point, reach: titleReach),
              let hit = AccessibilityElement.at(point),
              let window = AppWindow(containing: hit), !window.isFullScreen,
              let frame = window.frame else { return .other }
        switch hit.subrole {
        case kAXCloseButtonSubrole: return .closeButton(window)
        case kAXFullScreenButtonSubrole, kAXZoomButtonSubrole: return .greenButton(window)
        default: break
        }
        return isTitleBar(hit, depth: point.y - frame.minY) ? .titleBar(window) : .other
    }

    private static func isTitleBar(_ hit: AccessibilityElement, depth: CGFloat) -> Bool {
        guard depth >= 0, depth <= titleReach else { return false }
        switch hit.role {
        case kAXWindowRole, kAXToolbarRole: return true
        case kAXStaticTextRole: return [kAXWindowRole, kAXToolbarRole].contains(hit.parent?.role)
        case kAXGroupRole, kAXTabGroupRole, kAXSplitGroupRole: return depth <= customTitleReach
        default: return false
        }
    }

    private static func isInMenuBar(_ point: CGPoint) -> Bool {
        Displays.current().contains { display in
            display.frame.contains(point) && point.y < display.visible.minY
        }
    }
}
