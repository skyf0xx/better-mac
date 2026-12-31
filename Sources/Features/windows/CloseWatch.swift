import Foundation

/// Follows a window after its red button is clicked, until it closes or the user cancels.
struct CloseWatch {
    enum Outcome {
        case waiting, closed, cancelled
    }

    /// How long a window may stay open without a save prompt before the close counts as cancelled.
    static let patience: TimeInterval = 2

    private var lastSign: TimeInterval

    init(clickedAt time: TimeInterval) {
        lastSign = time
    }

    mutating func update(windowExists: Bool, isPrompting: Bool, at time: TimeInterval) -> Outcome {
        guard windowExists else { return .closed }
        if isPrompting { lastSign = time }
        return time - lastSign > Self.patience ? .cancelled : .waiting
    }
}
