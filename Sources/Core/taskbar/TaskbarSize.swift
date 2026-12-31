import CoreGraphics

/// How large the taskbar is. Everything follows from the size of its icons.
public struct TaskbarSize: Hashable, Sendable {
    public static let small = TaskbarSize(iconSize: 30)
    public static let medium = TaskbarSize(iconSize: 40)
    public static let large = TaskbarSize(iconSize: 48)
    public static let standard = medium

    public static let iconSizes: ClosedRange<CGFloat> = 30...80

    public let iconSize: CGFloat

    /// Rounds to whole points, within the allowed sizes.
    public init(iconSize: CGFloat) {
        self.iconSize = min(max(iconSize.rounded(), Self.iconSizes.lowerBound), Self.iconSizes.upperBound)
    }

    /// Larger icons get a little more room around them.
    public var barHeight: CGFloat { (iconSize * 11 / 9 + 11.3).rounded() }
    public var buttonSize: CGSize { CGSize(width: iconSize + 16, height: barHeight - 6) }
}

extension TaskbarSize: Codable {
    /// Version 1.2 and earlier saved a name.
    private static let names = ["small": small, "medium": medium, "large": large]

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let name = try? container.decode(String.self), let size = Self.names[name] {
            self = size
        } else {
            self.init(iconSize: try container.decode(CGFloat.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iconSize)
    }
}
