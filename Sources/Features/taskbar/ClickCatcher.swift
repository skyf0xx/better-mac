import AppKit
import SwiftUI

/// Handles clicks and drags in a window that never becomes active, which SwiftUI buttons can miss.
struct ClickCatcher: NSViewRepresentable {
    enum Drag {
        /// How far the pointer is to the right of where it was pressed.
        case moved(CGFloat)
        case ended
    }

    enum MenuPlace {
        case leftEdge
        case pointer
    }

    struct FileTarget {
        /// Files are being held over the view.
        let hover: (Bool) -> Void
        let accept: ([URL]) -> Void
    }

    var click: () -> Void = {}
    var drag: ((Drag) -> Void)?
    var menuPlace = MenuPlace.leftEdge
    var menu: (() -> NSMenu)?
    var fileDrop: FileTarget?

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.actions = self
        if fileDrop != nil, view.registeredDraggedTypes.isEmpty { view.registerForDraggedTypes(FileDrop.types) }
    }

    final class CatcherView: NSView {
        /// Smaller movements still count as a click.
        private static let dragThreshold: CGFloat = 5

        var actions = ClickCatcher()
        private var pressedX: CGFloat = 0
        private var isDragging = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        // Positions are in window coordinates, because this view moves along with a drag.
        override func mouseDown(with event: NSEvent) {
            pressedX = event.locationInWindow.x
            isDragging = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let drag = actions.drag else { return }
            let distance = event.locationInWindow.x - pressedX
            if abs(distance) >= Self.dragThreshold { isDragging = true }
            if isDragging { drag(.moved(distance)) }
        }

        override func mouseUp(with event: NSEvent) {
            if isDragging {
                isDragging = false
                actions.drag?(.ended)
            } else if bounds.contains(convert(event.locationInWindow, from: nil)) {
                actions.click()
            }
        }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
            let operation = FileDrop.deletion(sender)
            actions.fileDrop?.hover(operation != [])
            return operation
        }

        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { FileDrop.deletion(sender) }
        override func draggingExited(_ sender: (any NSDraggingInfo)?) { actions.fileDrop?.hover(false) }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            actions.fileDrop?.hover(false)
            guard let target = actions.fileDrop, FileDrop.deletion(sender) != [] else { return false }
            target.accept(FileDrop.files(sender))
            return true
        }

        override func rightMouseDown(with event: NSEvent) {
            let x = actions.menuPlace == .pointer ? convert(event.locationInWindow, from: nil).x : 0
            actions.menu?().popUp(positioning: nil, at: NSPoint(x: x, y: bounds.maxY + 6), in: self)
        }
    }
}
