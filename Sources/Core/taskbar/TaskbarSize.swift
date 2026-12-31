import CoreGraphics

public enum TaskbarSize: String, CaseIterable, Codable, Sendable {
    case small, medium, large

    public static let standard = TaskbarSize.medium

    public var barHeight: CGFloat {
        switch self {
        case .small: 48
        case .medium: 60
        case .large: 70
        }
    }

    public var iconSize: CGFloat {
        switch self {
        case .small: 30
        case .medium: 40
        case .large: 48
        }
    }

    public var buttonSize: CGSize { CGSize(width: iconSize + 16, height: barHeight - 6) }
}
