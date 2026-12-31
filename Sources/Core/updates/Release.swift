import Foundation

/// A published version of the app.
public struct Release: Equatable, Sendable {
    /// Downloads are only ever opened from the project's own pages.
    private static let home = "https://github.com/skyf0xx/better-mac/"

    public let version: String
    /// The disk image, or the release's page when it has none.
    public let download: URL

    public init(version: String, download: URL) {
        self.version = version
        self.download = download
    }

    private struct Answer: Decodable {
        struct Asset: Decodable {
            let browser_download_url: URL
        }

        let tag_name: String
        let html_url: URL
        let assets: [Asset]
    }

    /// Reads GitHub's description of a release.
    public init(json: Data) throws {
        let answer = try JSONDecoder().decode(Answer.self, from: json)
        let image = answer.assets.map(\.browser_download_url).first { $0.pathExtension == "dmg" }
        let link = image ?? answer.html_url
        guard link.absoluteString.hasPrefix(Self.home) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "The release links to another site."))
        }
        version = answer.tag_name.hasPrefix("v") ? String(answer.tag_name.dropFirst()) : answer.tag_name
        download = link
    }

    /// Compares number by number, so 1.20 is newer than 1.9, and 1.20.0 is the same as 1.20.
    public func isNewer(than installed: String) -> Bool {
        var mine = Self.numbers(version), theirs = Self.numbers(installed)
        let length = max(mine.count, theirs.count)
        mine += Array(repeating: 0, count: length - mine.count)
        theirs += Array(repeating: 0, count: length - theirs.count)
        return theirs.lexicographicallyPrecedes(mine)
    }

    private static func numbers(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 }
    }
}
