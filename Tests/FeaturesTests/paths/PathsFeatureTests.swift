import DeskRuntime
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct CopiedPathTests {
    @Test func isEmptyUntilAPathIsCopied() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "paths-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let explorer = CopiedPath(settings: SettingsStore(directory: directory))
        let shell = CopiedPath(settings: SettingsStore(directory: directory))
        #expect(shell.value.isEmpty)
        try explorer.save("/Library/Fonts")
        #expect(shell.value == "/Library/Fonts")
    }
}
