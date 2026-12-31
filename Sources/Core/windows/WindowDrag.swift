import CoreGraphics

/// Follows one press of the mouse button and reports the snap zone once the window itself is moving.
public struct WindowDrag: Equatable, Sendable {
    public let window: WindowID
    public let startFrame: CGRect
    public private(set) var isMoving = false
    public private(set) var zone: SnapZone?

    public init(window: WindowID, startFrame: CGRect) {
        self.window = window
        self.startFrame = startFrame
    }

    /// A resize also changes the origin, so only a move at constant size counts.
    public mutating func update(pointer: CGPoint, frame: CGRect, layout: ScreenLayout) {
        if !isMoving {
            isMoving = frame.origin != startFrame.origin && frame.size == startFrame.size
        }
        zone = isMoving ? SnapZone.at(pointer, in: layout) : nil
    }
}
