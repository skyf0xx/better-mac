import Foundation

/// Decides which names a search finds. Upper case and accents do not matter.
public struct NameFilter: Equatable, Sendable {
    private let words: [String]
    /// Set when the text uses * or ?, which must then describe the whole name.
    private let pattern: [Character]?

    /// Nil when there is nothing to search for.
    public init?(_ text: String) {
        let plain = Self.plain(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !plain.isEmpty else { return nil }
        let isPattern = plain.contains { $0 == "*" || $0 == "?" }
        pattern = isPattern ? Array(plain) : nil
        words = isPattern ? [] : plain.split(separator: " ").map(String.init)
    }

    public func matches(_ name: String) -> Bool {
        let plain = Self.plain(name)
        guard let pattern else { return words.allSatisfy(plain.contains) }
        return Self.fits(Array(plain), pattern)
    }

    private static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Goes back to the last * when a later part does not fit, which keeps long names fast.
    private static func fits(_ name: [Character], _ pattern: [Character]) -> Bool {
        var at = 0, step = 0, star: Int?, resume = 0
        while at < name.count {
            if step < pattern.count, pattern[step] == "*" {
                star = step
                resume = at
                step += 1
            } else if step < pattern.count, pattern[step] == "?" || pattern[step] == name[at] {
                at += 1
                step += 1
            } else if let last = star {
                resume += 1
                at = resume
                step = last + 1
            } else {
                return false
            }
        }
        return pattern[step...].allSatisfy { $0 == "*" }
    }
}
