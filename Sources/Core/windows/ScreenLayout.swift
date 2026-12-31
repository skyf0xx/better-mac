import CoreGraphics

/// One display, in global coordinates with the origin at the top left of the main display.
public struct Display: Equatable, Sendable {
    public let frame: CGRect
    /// The frame without the menu bar.
    public let visible: CGRect
    public let isMain: Bool

    public init(frame: CGRect, visible: CGRect, isMain: Bool) {
        self.frame = frame
        self.visible = visible
        self.isMain = isMain
    }
}

public struct ScreenLayout: Equatable, Sendable {
    public let displays: [Display]
    /// Height kept free at the bottom of the main display.
    public let taskbarHeight: CGFloat

    public init(displays: [Display], taskbarHeight: CGFloat) {
        self.displays = displays
        self.taskbarHeight = taskbarHeight
    }

    public func usableArea(of display: Display) -> CGRect {
        guard display.isMain else { return display.visible }
        var area = display.visible
        area.size.height = min(area.height, display.frame.maxY - taskbarHeight - area.minY)
        return area
    }

    /// The display showing most of the window, or the nearest one when it is off screen.
    public func display(for window: CGRect) -> Display? {
        let overlaps = displays.map { ($0, $0.frame.intersection(window)) }
            .filter { !$0.1.isNull && !$0.1.isEmpty }
        if let best = overlaps.max(by: { $0.1.width * $0.1.height < $1.1.width * $1.1.height }) { return best.0 }
        let center = CGPoint(x: window.midX, y: window.midY)
        return displays.min { $0.frame.distance(to: center) < $1.frame.distance(to: center) }
    }

    public func display(at point: CGPoint) -> Display? {
        displays.min { $0.frame.distance(to: point) < $1.frame.distance(to: point) }
    }
}

extension CGRect {
    func distance(to point: CGPoint) -> CGFloat {
        let dx = max(minX - point.x, 0, point.x - maxX)
        let dy = max(minY - point.y, 0, point.y - maxY)
        return hypot(dx, dy)
    }

    func isClose(to other: CGRect, tolerance: CGFloat) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(maxX - other.maxX) <= tolerance && abs(maxY - other.maxY) <= tolerance
    }
}
