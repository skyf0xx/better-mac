import ApplicationServices
import DeskCore

@_silgen_name("_AXUIElementGetWindow")
private func AXUIElementGetWindow(_ element: AXUIElement, _ number: UnsafeMutablePointer<CGWindowID>) -> AXError

@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> Int32

@_silgen_name("CGSCopySpacesForWindows")
private func CGSCopySpacesForWindows(_ connection: Int32, _ mask: Int32, _ windows: CFArray) -> Unmanaged<CFArray>?

/// What the window server knows about windows on every Space. Uses private macOS calls.
@MainActor
public enum WindowServer {
    private static let everySpace: Int32 = 7

    public static func id(of window: AccessibilityElement) -> WindowID? {
        var number: CGWindowID = 0
        return AXUIElementGetWindow(window.raw, &number) == .success && number != 0 ? WindowID(number) : nil
    }

    /// Normal windows of one app that belong to a Space. Windows an app keeps hidden belong to none.
    public static func windows(of pid: pid_t) -> Set<WindowID> {
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let numbers = list.compactMap { info -> CGWindowID? in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
                  info[kCGWindowLayer as String] as? Int == 0,
                  info[kCGWindowAlpha as String] as? Double ?? 0 > 0 else { return nil }
            return info[kCGWindowNumber as String] as? CGWindowID
        }
        return Set(numbers.filter(isOnASpace).map(WindowID.init))
    }

    /// Whether the point is near the top of any visible normal window, where title bars are.
    public static func isNearWindowTop(_ point: CGPoint, reach: CGFloat) -> Bool {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return false }
            return CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: min(reach, frame.height)).contains(point)
        }
    }

    private static func isOnASpace(_ number: CGWindowID) -> Bool {
        let spaces = CGSCopySpacesForWindows(CGSMainConnectionID(), everySpace, [number] as CFArray)?.takeRetainedValue()
        return spaces.map { CFArrayGetCount($0) > 0 } ?? false
    }
}
