import AppKit
import DeskCore

@MainActor
public enum Displays {
    /// Height the taskbar keeps free on the main display. Zero while no taskbar runs.
    public static var taskbarHeight: CGFloat = 0

    public static func current() -> [Display] {
        guard let main = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map { screen in
            Display(
                frame: flipped(screen.frame, mainHeight: main.frame.height),
                visible: flipped(screen.visibleFrame, mainHeight: main.frame.height),
                isMain: screen == main
            )
        }
    }

    public static func layout() -> ScreenLayout {
        ScreenLayout(displays: current(), taskbarHeight: taskbarHeight)
    }

    /// Converts between AppKit's bottom-left origin and the top-left origin of Accessibility. Its own inverse.
    public static func flipped(_ rect: CGRect, mainHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
