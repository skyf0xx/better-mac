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
    static let currentSpaces: Int32 = 5
    static let everySpace: Int32 = 7

    public static func id(of window: AccessibilityElement) -> WindowID? {
        var number: CGWindowID = 0
        return AXUIElementGetWindow(window.raw, &number) == .success && number != 0 ? WindowID(number) : nil
    }

    /// Open windows of one app on every Space, including minimised ones.
    ///
    /// The window server also lists closed windows that an app keeps in memory. On the current Space the app's own list
    /// settles which are open. On other Spaces nothing tells them apart, so all of them count as open.
    public static func windows(of pid: pid_t) -> Set<WindowID> {
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let numbers = list.compactMap { info -> CGWindowID? in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
                  info[kCGWindowLayer as String] as? Int == 0,
                  info[kCGWindowAlpha as String] as? Double ?? 0 > 0 else { return nil }
            return info[kCGWindowNumber as String] as? CGWindowID
        }
        let assigned = numbers.filter { isAssigned($0, to: everySpace) }
        let reported: [AXUIElement]? = AccessibilityElement.app(pid).value(kAXWindowsAttribute)
        guard let reported else { return Set(assigned.map(WindowID.init)) }
        let showing = showingSpaces()
        let elsewhere = assigned.filter { !isShowing($0, on: showing) }.map(WindowID.init)
        return Set(elsewhere).union(reported.compactMap { id(of: AccessibilityElement($0)) })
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

    static func isAssigned(_ number: CGWindowID, to spaces: Int32) -> Bool {
        !self.spaces(of: number, matching: spaces).isEmpty
    }

    /// The Space that each display is showing.
    static func showingSpaces(_ displays: [[String: Any]] = FullScreenSpace.displays()) -> Set<UInt64> {
        Set(displays.compactMap { (($0["Current Space"] as? [String: Any])?["id64"] as? NSNumber)?.uint64Value })
    }

    /// While the user switches Spaces or uses Mission Control, the window server counts windows of other Spaces as current,
    /// before their apps list them. The Space each display is showing stays right.
    static func isShowing(_ number: CGWindowID, on showing: Set<UInt64>) -> Bool {
        guard !showing.isEmpty else { return isAssigned(number, to: currentSpaces) }
        return spaces(of: number, matching: everySpace).contains(where: showing.contains)
    }

    private static func spaces(of number: CGWindowID, matching mask: Int32) -> [UInt64] {
        let found = CGSCopySpacesForWindows(CGSMainConnectionID(), mask, [number] as CFArray)?.takeRetainedValue()
        return (found as? [NSNumber] ?? []).map(\.uint64Value)
    }
}
