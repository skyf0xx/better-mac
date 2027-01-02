import AppKit

/// The lines that set widths are a point or so wide. These take a press from a little to each side.
enum Dividers {
    static let reach: CGFloat = 8

    static func grabArea(of line: NSRect) -> NSRect { line.insetBy(dx: -reach, dy: 0) }
}

/// Two panes side by side, with a divider that is easy to take hold of.
final class PaneSplitView: NSSplitView, NSSplitViewDelegate {
    override init(frame: NSRect) {
        super.init(frame: frame)
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Split view is created in code") }

    func splitView(
        _ splitView: NSSplitView, effectiveRect proposed: NSRect, forDrawnRect drawn: NSRect, ofDividerAt index: Int
    ) -> NSRect {
        Dividers.grabArea(of: drawn)
    }
}

/// A column header whose edges resize from further away than the system's.
final class ColumnHeaderView: NSTableHeaderView {
    override func resetCursorRects() {
        super.resetCursorRects()
        for index in tableView?.tableColumns.indices ?? 0..<0 {
            addCursorRect(Dividers.grabArea(of: edge(of: index)), cursor: .columnResize)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let start = convert(event.locationInWindow, from: nil)
        // A double click is left to the system.
        guard event.clickCount == 1, let column = column(resizedAt: start), let window else { return super.mouseDown(with: event) }
        let width = column.width
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), next.type == .leftMouseDragged {
            let moved = convert(next.locationInWindow, from: nil).x - start.x
            column.width = min(max(width + moved, column.minWidth), column.maxWidth)
        }
        window.invalidateCursorRects(for: self)
    }

    func column(resizedAt point: NSPoint) -> NSTableColumn? {
        guard let columns = tableView?.tableColumns else { return nil }
        return columns.indices.first { Dividers.grabArea(of: edge(of: $0)).contains(point) }.map { columns[$0] }
    }

    /// The line at the right end of a column.
    private func edge(of index: Int) -> NSRect {
        let header = headerRect(ofColumn: index)
        return NSRect(x: header.maxX, y: header.minY, width: 0, height: header.height)
    }
}

/// Shows the resize pointer over the whole grab area. The lists beside a line set the arrow again as the pointer moves,
/// so this has the last word.
final class ExplorerWindow: NSWindow {
    private var isResizePointer = false

    override func sendEvent(_ event: NSEvent) {
        super.sendEvent(event)
        guard event.type == .mouseMoved || event.type == .cursorUpdate else { return }
        let isOnLine = isOnResizeLine(event.locationInWindow)
        if isOnLine { NSCursor.columnResize.set() } else if isResizePointer { NSCursor.arrow.set() }
        isResizePointer = isOnLine
    }

    private func isOnResizeLine(_ point: NSPoint) -> Bool {
        guard let frame = contentView?.superview, let view = frame.hitTest(frame.convert(point, from: nil)) else { return false }
        // A split view is hit only around its dividers, its panes cover the rest.
        if view is NSSplitView { return true }
        guard let header = view as? ColumnHeaderView else { return false }
        return header.column(resizedAt: header.convert(point, from: nil)) != nil
    }
}
