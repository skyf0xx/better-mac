import Foundation

/// Splits a browser's Accessibility window title into the page and the profile.
public struct BrowserTitle: Equatable, Sendable {
    /// Browsers that name the profile after their own name, by bundle identifier.
    private static let names = [
        "com.microsoft.edgemac": "Microsoft Edge",
        "com.google.Chrome": "Google Chrome",
    ]

    public let page: String
    /// Nil when the title does not name a profile.
    public let profile: String?

    public static func isBrowserWithProfiles(_ bundleID: String) -> Bool { names[bundleID] != nil }

    public init(_ title: String, bundleID: String) {
        // Edge puts a zero-width space inside its own name.
        let clean = title.replacingOccurrences(of: "\u{200B}", with: "")
        guard let name = Self.names[bundleID], let range = clean.range(of: " - \(name)", options: .backwards) else {
            page = clean
            profile = nil
            return
        }
        page = String(clean[..<range.lowerBound])
        let rest = clean[range.upperBound...]
        let found = rest.hasPrefix(" - ") ? rest.dropFirst(3).trimmingCharacters(in: .whitespaces) : ""
        profile = found.isEmpty ? nil : found
    }
}
