import AppKit
import SwiftUI

extension View {
    /// Reports the pointer entering and leaving. SwiftUI's own `onHover` stays silent while another app is active.
    func onHoverAlways(_ action: @escaping (Bool) -> Void) -> some View {
        background(HoverArea(action: action))
    }
}

private struct HoverArea: NSViewRepresentable {
    let action: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView { TrackingView() }
    func updateNSView(_ view: TrackingView, context: Context) { view.action = action }

    final class TrackingView: NSView {
        var action: (Bool) -> Void = { _ in }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        override func mouseEntered(with event: NSEvent) { action(true) }
        override func mouseExited(with event: NSEvent) { action(false) }
    }
}
