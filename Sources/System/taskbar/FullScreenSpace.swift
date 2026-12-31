import AppKit
import DeskCore

/// Tells whether the main display is showing a full-screen app.
@MainActor
public enum FullScreenSpace {
    private typealias Connection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let connection = PrivateSymbol.find("CGSMainConnectionID", as: Connection.self)
    private static let copySpaces = PrivateSymbol.find("CGSCopyManagedDisplaySpaces", as: CopySpaces.self)
    private static let fullScreenType = 4

    public static func isShowing() -> Bool {
        hasFullScreenSpace() || coversMainDisplay(AppWindow.focused()?.frame, displays: Displays.current())
    }

    private static func hasFullScreenSpace() -> Bool {
        isFullScreen(displays(), mainDisplay: mainDisplayID())
    }

    /// The displays with their Spaces, as the window server describes them.
    static func displays() -> [[String: Any]] {
        guard let connection, let copySpaces else { return [] }
        return copySpaces(connection())?.takeRetainedValue() as? [[String: Any]] ?? []
    }

    static func isFullScreen(_ displays: [[String: Any]], mainDisplay: String?) -> Bool {
        currentSpace(displays, mainDisplay: mainDisplay)?["type"] as? Int == fullScreenType
    }

    /// The Space showing on the main display, which the window server calls either "Main" or by its identifier.
    static func currentSpace(_ displays: [[String: Any]], mainDisplay: String?) -> [String: Any]? {
        let main = displays.first { display in
            let name = display["Display Identifier"] as? String
            return name == "Main" || (name != nil && name == mainDisplay)
        }
        return main?["Current Space"] as? [String: Any]
    }

    /// Some players fill the display with an ordinary window, covering the menu bar, instead of using a full-screen Space.
    static func coversMainDisplay(_ window: CGRect?, displays: [Display]) -> Bool {
        guard let window, let main = displays.first(where: \.isMain) else { return false }
        return window.contains(main.frame)
    }

    static func mainDisplayID() -> String? {
        guard let id = CGDisplayCreateUUIDFromDisplayID(CGMainDisplayID())?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, id) as String
    }
}
