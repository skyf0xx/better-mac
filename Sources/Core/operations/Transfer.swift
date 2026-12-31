import Foundation

public enum TransferKind: Equatable, Sendable {
    case copy
    case move
}

/// What to do with items whose names are already used at the destination.
public enum ClashChoice: Equatable, Sendable {
    case replace
    case skip
    case keepBoth
}

/// Decides whether a drop copies or moves, the way Finder and Windows do.
public struct DropRule: Equatable, Sendable {
    public var allowsCopy: Bool
    public var allowsMove: Bool
    public var holdsOption: Bool
    public var holdsCommand: Bool

    public init(allowsCopy: Bool, allowsMove: Bool, holdsOption: Bool = false, holdsCommand: Bool = false) {
        self.allowsCopy = allowsCopy
        self.allowsMove = allowsMove
        self.holdsOption = holdsOption
        self.holdsCommand = holdsCommand
    }

    /// Nil when the drop would do nothing or is not possible.
    public func kind(sources: [URL], folder: URL, isSameDrive: Bool) -> TransferKind? {
        guard !sources.isEmpty, !sources.contains(where: { FolderPath.contains(folder, in: $0) }) else { return nil }
        let wanted: TransferKind = holdsOption ? .copy : (holdsCommand || isSameDrive ? .move : .copy)
        let kind: TransferKind? = switch wanted {
        case .copy: allowsCopy ? .copy : nil
        case .move: allowsMove ? .move : (allowsCopy ? .copy : nil)
        }
        let isAlreadyThere = sources.allSatisfy { $0.deletingLastPathComponent().path == folder.path }
        return isAlreadyThere && !(kind == .copy && holdsOption) ? nil : kind
    }
}
