import Foundation

/// Keeps one JSON file per key on this Mac.
@MainActor
public final class SettingsStore {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public static func standard() -> SettingsStore {
        SettingsStore(directory: URL.applicationSupportDirectory.appending(path: "MacDesktop", directoryHint: .isDirectory))
    }

    /// Returns nil when nothing was saved. Throws when a saved file cannot be read, so callers never overwrite it by accident.
    public func load<Value: Decodable>(_ type: Value.Type, for key: String) throws -> Value? {
        let url = file(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    public func save(_ value: some Encodable, for key: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file(for: key), options: .atomic)
    }

    public func remove(_ key: String) throws {
        let url = file(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private func file(for key: String) -> URL {
        directory.appending(path: "\(key).json")
    }
}
