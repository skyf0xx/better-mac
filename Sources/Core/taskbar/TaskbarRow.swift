import CoreGraphics

/// Where the buttons of the row sit, measured from the left end of the taskbar.
public struct TaskbarRow: Equatable, Sendable {
    static let margin: CGFloat = 6
    static let spacing: CGFloat = 2

    public let buttonWidth: CGFloat
    public let iconSize: CGFloat
    /// The empty places before each button. A crowded taskbar gives these up, from the right, before buttons shrink.
    public let gaps: [Int]
    private let lastPlace: Int
    private var step: CGFloat { buttonWidth + Self.spacing }

    /// Buttons that do not fit the width of the taskbar become narrower, and their icons smaller.
    public init(size: TaskbarSize, count: Int, width: CGFloat, gaps: [Int] = []) {
        let places = max(Int((width - 2 * Self.margin) / (size.buttonSize.width + Self.spacing)), 0)
        var room = max(places - count, 0)
        self.gaps = (0..<count).map { index in
            let gap = min(index < gaps.count ? gaps[index] : 0, room)
            room -= gap
            return gap
        }
        let share = (width - 2 * Self.margin) / CGFloat(max(count, 1)) - Self.spacing
        buttonWidth = min(size.buttonSize.width, max(share, 1))
        iconSize = min(size.iconSize, max(buttonWidth - 4, 1))
        lastPlace = max(max(places, count) - 1, 0)
    }

    /// The place of the grid where a button sits.
    public func place(of index: Int) -> Int { index + gaps.prefix(index + 1).reduce(0, +) }

    public func left(of index: Int) -> CGFloat { left(ofPlace: place(of: index)) }

    private func left(ofPlace place: Int) -> CGFloat { Self.margin + CGFloat(place) * step }

    public func center(of index: Int) -> CGFloat { left(of: index) + buttonWidth / 2 }

    /// Keeps a dragged button within the grid.
    public func clamped(_ left: CGFloat) -> CGFloat { min(max(left, self.left(ofPlace: 0)), self.left(ofPlace: lastPlace)) }

    /// The place of the grid nearest to a dragged button.
    public func index(nearest left: CGFloat) -> Int { Int(((clamped(left) - Self.margin) / step).rounded()) }
}
