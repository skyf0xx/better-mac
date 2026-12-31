import Foundation

/// How a listing is ordered. Folders always come before files.
public struct FolderSort: Codable, Equatable, Sendable {
    public enum Key: String, Codable, CaseIterable, Sendable {
        case name
        case modified
        case kind
        case size
    }

    public var key: Key
    public var isAscending: Bool

    public init(_ key: Key = .name, isAscending: Bool = true) {
        self.key = key
        self.isAscending = isAscending
    }

    /// Choosing the same key again reverses it. Dates and sizes start with the newest and largest.
    public mutating func choose(_ key: Key) {
        if key == self.key {
            isAscending.toggle()
        } else {
            self = FolderSort(key, isAscending: key == .name || key == .kind)
        }
    }

    public func sorted(_ items: [FolderItem]) -> [FolderItem] {
        items.sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            let order = compare(a, b)
            if order != .orderedSame { return order == (isAscending ? .orderedAscending : .orderedDescending) }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    private func compare(_ a: FolderItem, _ b: FolderItem) -> ComparisonResult {
        switch key {
        case .name: a.name.localizedStandardCompare(b.name)
        case .kind: a.kind.localizedStandardCompare(b.kind)
        case .modified: Self.order(a.modified ?? .distantPast, b.modified ?? .distantPast)
        case .size: Self.order(a.size ?? -1, b.size ?? -1)
        }
    }

    private static func order<Value: Comparable>(_ a: Value, _ b: Value) -> ComparisonResult {
        a < b ? .orderedAscending : (a > b ? .orderedDescending : .orderedSame)
    }
}
