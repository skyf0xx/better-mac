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
    var middleClick: (() -> Void)?
    /// The main button went down, or came up again.
    var press: (Bool) -> Void = { _ in }
    var drag: ((Drag) -> Void)?
    var menuPlace = MenuPlace.leftEdge
    var menu: (() -> NSMenu)?
    var fileDrop: FileTarget?
    /// The file that dragging this view takes along.
    var file: URL?
    /// The file was dropped somewhere that took it.
    var fileDragged: () -> Void = {}

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.actions = self
        if fileDrop != nil, view.registeredDraggedTypes.isEmpty { view.registerForDraggedTypes(FileDrop.types) }
    }

    final class CatcherView: NSView, NSDraggingSource {
        /// Smaller movements still count as a click.
        private static let dragThreshold: CGFloat = 5

        var actions = ClickCatcher()
        private var pressed = NSPoint.zero
        private var isDragging = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        // Positions are in window coordinates, because this view moves along with a drag.
        override func mouseDown(with event: NSEvent) {
            pressed = event.locationInWindow
            isDragging = false
            actions.press(true)
        }

        override func mouseDragged(with event: NSEvent) {
            if let file = actions.file { return dragOut(file, with: event) }
            guard let drag = actions.drag else { return }
            let distance = event.locationInWindow.x - pressed.x
            if abs(distance) >= Self.dragThreshold { isDragging = true }
            if isDragging { drag(.moved(distance)) }
        }

        private func dragOut(_ file: URL, with event: NSEvent) {
            guard !isDragging, abs(event.locationInWindow.x - pressed.x) >= Self.dragThreshold
                    || abs(event.locationInWindow.y - pressed.y) >= Self.dragThreshold else { return }
            isDragging = true
            let item = NSDraggingItem(pasteboardWriter: file as NSURL)
            let at = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(NSRect(x: at.x - 16, y: at.y - 16, width: 32, height: 32), contents: NSWorkspace.shared.icon(forFile: file.path))
            beginDraggingSession(with: [item], event: event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            FileDrop.offered
        }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            if operation != [] { actions.fileDragged() }
        }

        override func otherMouseDown(with event: NSEvent) {
            // Taking the press is what brings the release here.
            if event.buttonNumber != 2 || actions.middleClick == nil { super.otherMouseDown(with: event) }
        }

        override func otherMouseUp(with event: NSEvent) {
            guard event.buttonNumber == 2, let middleClick = actions.middleClick else { return super.otherMouseUp(with: event) }
            if bounds.contains(convert(event.locationInWindow, from: nil)) { middleClick() }
        }

        override func mouseUp(with event: NSEvent) {
            actions.press(false)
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
