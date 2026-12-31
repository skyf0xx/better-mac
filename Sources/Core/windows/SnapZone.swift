import CoreGraphics

public enum SnapZone: CaseIterable, Sendable {
    /// Fills the area, as maximising does.
    case top
    case left, right
    case topLeft, topRight, bottomLeft, bottomRight

    /// How near the pointer must be to a side of the display.
    static let edgeReach: CGFloat = 4
    /// How much of a side, measured from each end, counts as a corner.
    static let cornerReach: CGFloat = 140

    /// The zone for a pointer position during a drag, or nil away from the sides.
    public static func at(_ point: CGPoint, in layout: ScreenLayout) -> SnapZone? {
        guard let display = layout.display(at: point) else { return nil }
        let frame = display.frame
        let nearLeft = point.x <= frame.minX + edgeReach
        let nearRight = point.x >= frame.maxX - edgeReach
        guard nearLeft || nearRight else { return point.y <= frame.minY + edgeReach ? .top : nil }
        if point.y <= frame.minY + cornerReach { return nearLeft ? .topLeft : .topRight }
        if point.y >= frame.maxY - cornerReach { return nearLeft ? .bottomLeft : .bottomRight }
        return nearLeft ? .left : .right
    }

    public func frame(in area: CGRect) -> CGRect {
        let halfWidth = (area.width / 2).rounded(.down)
        let halfHeight = (area.height / 2).rounded(.down)
        let rightX = area.minX + halfWidth
        let bottomY = area.minY + halfHeight
        return switch self {
        case .top: area
        case .left: CGRect(x: area.minX, y: area.minY, width: halfWidth, height: area.height)
        case .right: CGRect(x: rightX, y: area.minY, width: area.maxX - rightX, height: area.height)
        case .topLeft: CGRect(x: area.minX, y: area.minY, width: halfWidth, height: halfHeight)
        case .topRight: CGRect(x: rightX, y: area.minY, width: area.maxX - rightX, height: halfHeight)
        case .bottomLeft: CGRect(x: area.minX, y: bottomY, width: halfWidth, height: area.maxY - bottomY)
        case .bottomRight: CGRect(x: rightX, y: bottomY, width: area.maxX - rightX, height: area.maxY - bottomY)
        }
    }

    /// The zone that a window fills, or nil when it has a place of its own.
    public static func filled(by frame: CGRect, in area: CGRect) -> SnapZone? {
        allCases.first { frame.isClose(to: $0.frame(in: area), tolerance: WindowPlacements.tolerance) }
    }
}
