import AppKit
import SwiftUI

extension View {
    /// Reports the pointer entering and leaving. SwiftUI's own `onHover` stays silent while another app is active.
    /// With `followsLayout`, a view that moves to or from a resting pointer is told too.
    func onHoverAlways(followsLayout: Bool = false, _ action: @escaping (Bool) -> Void) -> some View {
        background(HoverArea(followsLayout: followsLayout, action: action))
    }
}

private struct HoverArea: NSViewRepresentable {
    let followsLayout: Bool
    let action: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView { TrackingView() }
    func updateNSView(_ view: TrackingView, context: Context) {
        view.followsLayout = followsLayout
        view.action = action
    }

    final class TrackingView: NSView {
        var followsLayout = false
        var action: (Bool) -> Void = { _ in }
        private var isInside = false

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
            // Waits for the layout to finish, because the action changes what is laid out.
            if followsLayout { DispatchQueue.main.async { [weak self] in self?.checkPointer() } }
        }

        private func checkPointer() {
            guard let window, window.isVisible, !window.ignoresMouseEvents else { return }
            report(bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)))
        }

        private func report(_ inside: Bool) {
            guard inside != isInside else { return }
            isInside = inside
            action(inside)
        }

        override func mouseEntered(with event: NSEvent) { report(true) }
        override func mouseExited(with event: NSEvent) { report(false) }
    }
}
