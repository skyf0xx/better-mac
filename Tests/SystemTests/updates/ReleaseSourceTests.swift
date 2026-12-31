import Foundation
import Testing
@testable import DeskSystem

struct ReleaseSourceTests {
    @Test func readsAPublishedRelease() async throws {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{"tag_name":"v3.0","html_url":"https://github.com/skyf0xx/better-mac/releases/tag/v3.0","assets":[]}"#.utf8).write(to: file)
        #expect(try await ReleaseSource.latest(from: file).version == "3.0")
    }

    @Test func aMissingReleaseIsAnError() async {
        await #expect(throws: (any Error).self) { try await ReleaseSource.latest(from: URL(filePath: "/no/such/release")) }
    }
}
