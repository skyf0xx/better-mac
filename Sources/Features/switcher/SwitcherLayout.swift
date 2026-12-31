import CoreGraphics

/// The largest cards that let every window fit on screen.
struct SwitcherLayout: Equatable {
    static let spacing: CGFloat = 8
    static let padding: CGFloat = 16
    static let titleHeight: CGFloat = 32
    private static let widths: [CGFloat] = [256, 224, 192, 160, 128]
    private static let screenShare: CGFloat = 0.9

    let cardWidth: CGFloat
    let columns: Int

    var pictureHeight: CGFloat { (cardWidth * 0.62).rounded() }
    var cardHeight: CGFloat { Self.titleHeight + pictureHeight + 24 }

    init(count: Int, screen: CGSize) {
        func columns(_ width: CGFloat) -> Int {
            let room = screen.width * Self.screenShare - 2 * Self.padding + Self.spacing
            return max(1, min(count, Int(room / (width + Self.spacing))))
        }
        func fits(_ width: CGFloat) -> Bool {
            let rows = CGFloat((count + columns(width) - 1) / columns(width))
            let card = Self.titleHeight + (width * 0.62).rounded() + 24
            return rows * (card + Self.spacing) + 2 * Self.padding <= screen.height * Self.screenShare
        }
        cardWidth = Self.widths.first(where: fits) ?? Self.widths[Self.widths.count - 1]
        self.columns = columns(cardWidth)
    }
}
