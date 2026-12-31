import CoreGraphics

public struct WindowID: Hashable, Codable, Sendable {
    public let number: UInt32

    public init(_ number: UInt32) {
        self.number = number
    }
}

/// Remembers which windows are maximised or snapped, and the frame each had before.
public struct WindowPlacements: Equatable, Codable, Sendable {
    private struct Placement: Equatable, Codable {
        let saved: CGRect
        /// The frame the window accepted, which can differ from the one requested.
        var placed: CGRect
        var isMaximised: Bool
    }

    /// Absorbs rounding by apps that resize in steps, such as terminals.
    static let tolerance: CGFloat = 12

    private var placements: [WindowID: Placement] = [:]

    public init() {}

    public func isMaximised(_ id: WindowID, frame: CGRect, area: CGRect) -> Bool {
        if frame.isClose(to: area, tolerance: Self.tolerance) { return true }
        guard let placement = current(id, frame: frame) else { return false }
        return placement.isMaximised
    }

    /// The frame to restore for a window that is still where it was placed.
    public func savedFrame(_ id: WindowID, frame: CGRect) -> CGRect? {
        current(id, frame: frame)?.saved
    }

    /// The frame that a maximise or restore action should request.
    public func toggleTarget(_ id: WindowID, frame: CGRect, area: CGRect) -> CGRect {
        guard isMaximised(id, frame: frame, area: area) else { return area }
        return savedFrame(id, frame: frame) ?? Self.defaultFrame(in: area)
    }

    /// Records a placement after the window has moved from `before` to `accepted`.
    public mutating func place(_ id: WindowID, from before: CGRect, accepted: CGRect, maximised: Bool) {
        let saved = current(id, frame: before)?.saved ?? before
        placements[id] = Placement(saved: saved, placed: accepted, isMaximised: maximised)
    }

    public mutating func forget(_ id: WindowID) {
        placements[id] = nil
    }

    public mutating func keepOnly(_ ids: Set<WindowID>) {
        placements = placements.filter { ids.contains($0.key) }
    }

    /// Where a placed window goes when dragged off its place: saved size, with the pointer at the same share of the title bar.
    public static func detachedFrame(saved: CGRect, placed: CGRect, pointer: CGPoint) -> CGRect {
        let share = placed.width > 0 ? min(max((pointer.x - placed.minX) / placed.width, 0), 1) : 0.5
        return CGRect(x: (pointer.x - saved.width * share).rounded(), y: placed.minY, width: saved.width, height: saved.height)
    }

    /// Used when a window was already maximised before this product saw it.
    static func defaultFrame(in area: CGRect) -> CGRect {
        area.insetBy(dx: (area.width * 0.15).rounded(), dy: (area.height * 0.15).rounded())
    }

    /// The user may have moved or resized the window since, which ends its placement.
    private func current(_ id: WindowID, frame: CGRect) -> Placement? {
        guard let placement = placements[id], placement.placed.isClose(to: frame, tolerance: Self.tolerance) else { return nil }
        return placement
    }
}
