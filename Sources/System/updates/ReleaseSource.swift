import DeskCore
import Foundation

/// Where the newest release is published.
public enum ReleaseSource {
    private static let latestRelease = URL(string: "https://api.github.com/repos/skyf0xx/better-mac/releases/latest")!

    public static func latest() async throws -> Release { try await latest(from: latestRelease) }

    static func latest(from url: URL) async throws -> Release {
        // A cached answer would hide a new release.
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { throw URLError(.badServerResponse) }
        return try Release(json: data)
    }
}
