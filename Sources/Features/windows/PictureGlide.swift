import AppKit
import DeskSystem

/// Shows a picture of a window and glides it between two frames, drawn by the graphics hardware.
@MainActor
final class PictureGlide {
    private static let fade: TimeInterval = 0.12
    /// Gives the real window time to redraw at its new size before the picture goes.
    private static let hold: TimeInterval = 0.05

    private let panel: NSPanel
    private let layer = CALayer()
    private let mainHeight: CGFloat

    /// Frames are in Accessibility coordinates.
    init?(picture: CGImage, from start: CGRect, to end: CGRect) {
        guard let main = NSScreen.screens.first else { return nil }
        mainHeight = main.frame.height
        let cover = NSScreen.screens.reduce(CGRect.null) { $0.union($1.frame) }
        panel = NSPanel(contentRect: cover, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        layer.contents = picture
        layer.contentsGravity = .resize
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = local(start)
        view.layer?.addSublayer(layer)
        CATransaction.commit()
        panel.orderFrontRegardless()
        CATransaction.flush()
        animate(to: local(end))
    }

    /// Where the picture is right now, in Accessibility coordinates.
    var frame: CGRect? {
        layer.presentation().map {
            Displays.flipped($0.frame.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY), mainHeight: mainHeight)
        }
    }

    func fadeOut() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fade
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 0
        } completionHandler: { [panel] in
            MainActor.assumeIsolated { panel.orderOut(nil) }
        }
    }

    func fadeOutAfterRedraw() {
        Task {
            try? await Task.sleep(for: .seconds(Self.hold))
            fadeOut()
        }
    }

    func remove() {
        panel.orderOut(nil)
    }

    private func animate(to end: CGRect) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(FrameGlide.duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.22, 0.9, 0.3, 1))
        layer.frame = end
        CATransaction.commit()
    }

    private func local(_ frame: CGRect) -> CGRect {
        Displays.flipped(frame, mainHeight: mainHeight).offsetBy(dx: -panel.frame.minX, dy: -panel.frame.minY)
    }
}
