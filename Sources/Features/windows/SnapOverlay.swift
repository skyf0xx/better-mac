import AppKit
import DeskSystem

/// The translucent preview of where a dragged window will land.
@MainActor
final class SnapOverlay {
    private static let inset: CGFloat = 6
    private let panel = NSPanel.outlineCanvas()

    init() {
        panel.contentView?.layer?.styleAsWindowOutline()
    }

    /// Takes a frame in Accessibility coordinates.
    func show(_ frame: CGRect) {
        guard let main = NSScreen.screens.first else { return }
        let target = Displays.flipped(frame.insetBy(dx: Self.inset, dy: Self.inset), mainHeight: main.frame.height)
        guard !panel.isVisible || panel.frame != target else { return }
        panel.setFrame(target, display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }
}
