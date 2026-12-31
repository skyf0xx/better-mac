import AppKit
import SwiftUI

/// Handles clicks in a window that never becomes active, which SwiftUI buttons can miss.
struct ClickCatcher: NSViewRepresentable {
    let click: () -> Void
    var menu: (() -> NSMenu)?

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.click = click
        view.makeMenu = menu
    }

    final class CatcherView: NSView {
        var click: () -> Void = {}
        var makeMenu: (() -> NSMenu)?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}

        override func mouseUp(with event: NSEvent) {
            if bounds.contains(convert(event.locationInWindow, from: nil)) { click() }
        }

        override func rightMouseDown(with event: NSEvent) {
            makeMenu?().popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY + 6), in: self)
        }
    }
}
