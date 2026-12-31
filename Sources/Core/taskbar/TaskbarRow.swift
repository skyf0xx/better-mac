import CoreGraphics

/// Where the buttons of the row sit, measured from the left end of the taskbar.
public struct TaskbarRow: Equatable, Sendable {
    static let margin: CGFloat = 6
    static let spacing: CGFloat = 2

    public let buttonWidth: CGFloat
    public let iconSize: CGFloat
    private let lastIndex: Int
    private var step: CGFloat { buttonWidth + Self.spacing }

    /// Buttons that do not fit the width of the taskbar become narrower, and their icons smaller.
    public init(size: TaskbarSize, count: Int, width: CGFloat) {
        let share = (width - 2 * Self.margin) / CGFloat(max(count, 1)) - Self.spacing
        buttonWidth = min(size.buttonSize.width, max(share, 1))
        iconSize = min(size.iconSize, max(buttonWidth - 4, 1))
        lastIndex = max(count - 1, 0)
    }

    public func left(of index: Int) -> CGFloat { Self.margin + CGFloat(index) * step }

    public func center(of index: Int) -> CGFloat { left(of: index) + buttonWidth / 2 }

    /// Keeps a dragged button within the row.
    public func clamped(_ left: CGFloat) -> CGFloat { min(max(left, self.left(of: 0)), self.left(of: lastIndex)) }

    /// The place nearest to a dragged button.
    public func index(nearest left: CGFloat) -> Int { Int(((clamped(left) - Self.margin) / step).rounded()) }
}
