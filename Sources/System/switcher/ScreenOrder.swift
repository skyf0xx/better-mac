import CoreGraphics
import DeskCore

/// The stacking order of the windows on screen.
@MainActor
public enum ScreenOrder {
    /// Normal windows on the current Space, front first.
    public static func frontToBack() -> [WindowID] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0 else { return nil }
            return (info[kCGWindowNumber as String] as? CGWindowID).map { WindowID($0) }
        }
    }
}
