/// A cut whose files are still being copied to the clipboard.
public struct PendingCut: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case waiting
        case taken
        case cancelled
    }

    private let countBefore: Int

    /// - Parameter countBefore: the clipboard's change count when the cut was pressed.
    public init(countBefore: Int) {
        self.countBefore = countBefore
    }

    /// Finder changes the clipboard once per copy, so a second change means something else was copied.
    public func outcome(count: Int, holdsFiles: Bool) -> Outcome {
        if count == countBefore { return .waiting }
        return count == countBefore + 1 && holdsFiles ? .taken : .cancelled
    }
}
