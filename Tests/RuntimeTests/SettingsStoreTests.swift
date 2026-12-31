import Foundation
import Testing
@testable import DeskRuntime

@MainActor
struct SettingsStoreTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "settings-\(UUID().uuidString)")

    @Test func savedValuesSurviveANewStore() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try SettingsStore(directory: directory).save(["a", "b"], for: "pins")
        #expect(try SettingsStore(directory: directory).load([String].self, for: "pins") == ["a", "b"])
    }

    @Test func missingValueIsNilAndRemovalIsRepeatable() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        #expect(try store.load(Int.self, for: "none") == nil)
        try store.save(1, for: "one")
        try store.remove("one")
        try store.remove("one")
        #expect(try store.load(Int.self, for: "one") == nil)
    }

    @Test func damagedFileThrows() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: directory.appending(path: "pins.json"))
        #expect(throws: DecodingError.self) { try SettingsStore(directory: directory).load([String].self, for: "pins") }
    }
}
