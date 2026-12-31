import AppKit
import DeskSystem

/// An outline that moves between two frames, drawn by the graphics hardware. Frames are in Accessibility coordinates.
@MainActor
final class GlidingOutline {
    private static let fade: TimeInterval = 0.12

    private let panel = NSPanel.outlineCanvas()
    private let layer = CALayer()

    init() {
        layer.styleAsWindowOutline()
        panel.contentView?.layer?.addSublayer(layer)
    }

    func glide(from start: CGRect, to end: CGRect, duration: TimeInterval) {
        guard let main = NSScreen.screens.first else { return }
        let cover = NSScreen.screens.reduce(CGRect.null) { $0.union($1.frame) }
        panel.setFrame(cover, display: false)
        func local(_ frame: CGRect) -> CGRect {
            Displays.flipped(frame, mainHeight: main.frame.height).offsetBy(dx: -cover.minX, dy: -cover.minY)
        }
        layer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = 1
        layer.frame = local(start)
        CATransaction.commit()
        panel.orderFrontRegardless()
        // Without a flush the two frames merge into one change and nothing glides.
        CATransaction.flush()
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.22, 0.9, 0.3, 1))
        layer.frame = local(end)
        CATransaction.commit()
    }

    func fadeOut() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(Self.fade)
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                // A new glide may have started during the fade.
                guard let self, self.layer.opacity == 0 else { return }
                self.panel.orderOut(nil)
            }
        }
        layer.opacity = 0
        CATransaction.commit()
    }
}
