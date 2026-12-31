import AppKit
import DeskSystem

/// The translucent preview of where a dragged window will land.
@MainActor
final class SnapOverlay {
    private static let inset: CGFloat = 6
    private let panel: NSPanel

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        view.layer?.cornerRadius = 10
        view.layer?.borderWidth = 2
        view.layer?.borderColor = NSColor.controlAccentColor.cgColor
        view.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.22).cgColor
        panel.contentView = view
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
